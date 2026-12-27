"""ParcelGuard HTTP API. Run python app.py and open http://127.0.0.1:8080/."""

import json
import os
import signal
import threading
import time

from flask import Flask, Response, jsonify, request
from prometheus_client import (
    CollectorRegistry,
    Counter,
    Gauge,
    Histogram,
    generate_latest,
)
from prometheus_client.exposition import CONTENT_TYPE_LATEST
from waitress import create_server
from werkzeug.exceptions import HTTPException

from lab import rehearse
from pricing import price


def read_input(fields):
    if request.mimetype != "application/json":
        raise ValueError("Use application/json")
    data = request.get_json()
    if not isinstance(data, dict) or set(data) != fields:
        raise ValueError("Expected fields: " + ", ".join(sorted(fields)))
    return data


def create_app(release="local", fault="", lab=False):
    app = Flask(__name__, static_folder="web", static_url_path="")
    app.config.update(MAX_CONTENT_LENGTH=2048, READY=True)
    lock = threading.Lock()
    registry = CollectorRegistry()
    requests = Counter(
        "parcel_quotes",
        "Quote requests by outcome",
        ["release", "outcome"],
        registry=registry,
    )
    latency = Histogram(
        "parcel_quote_seconds",
        "Time spent handling a quote",
        ["release"],
        buckets=(0.001, 0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 0.75, 1, 2),
        registry=registry,
    ).labels(release)
    decisions = Counter(
        "parcel_rehearsals", "Local rehearsal results", ["verdict"], registry=registry
    )
    Gauge(
        "parcel_python_threads", "Active Python threads", registry=registry
    ).set_function(threading.active_count)
    for outcome in ("ok", "invalid", "error"):
        requests.labels(release, outcome)

    @app.after_request
    def headers(response):
        response.headers["X-Parcel-Release"] = release
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["Content-Security-Policy"] = (
            "default-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'"
        )
        return response

    @app.errorhandler(HTTPException)
    def http_error(error):
        return jsonify(error.description), error.code

    @app.errorhandler(ValueError)
    def invalid(error):
        return jsonify(str(error)), 400

    @app.get("/")
    def home():
        return app.send_static_file("index.html")

    @app.get("/healthz")
    def health():
        return "ok"

    @app.get("/readyz")
    def ready():
        return "ready" if app.config["READY"] else ("draining", 503)

    @app.get("/api/info")
    def info():
        return {"release": release, "lab": lab, "runtime": "python"}

    @app.get("/metrics")
    def metrics():
        return Response(generate_latest(registry), content_type=CONTENT_TYPE_LATEST)

    @app.post("/api/quote")
    def quote():
        start = time.perf_counter()
        outcome = "invalid"
        try:
            if request.mimetype != "application/json":
                return jsonify("Use application/json"), 415
            data = read_input({"to", "grams", "service"})
            try:
                result = price(**data)
            except ValueError as exc:
                return jsonify(str(exc)), 422

            # Only deployment settings or an isolated rehearsal can inject faults.
            outcome = "error"
            heavy = data["grams"] > 20000 and data["service"] == "express"
            if fault == "overcharge" or (fault == "heavy" and heavy):
                result["totalPaise"] += 1000
            if fault == "slow":
                time.sleep(0.85)
            if fault == "outage":
                return jsonify("Service unavailable"), 503
            outcome = "ok"
            return result
        finally:
            elapsed = time.perf_counter() - start
            requests.labels(release, outcome).inc()
            latency.observe(elapsed)
            if not app.testing:
                print(
                    json.dumps(
                        {
                            "event": "quote",
                            "release": release,
                            "outcome": outcome,
                            "us": round(elapsed * 1_000_000),
                        }
                    ),
                    flush=True,
                )

    if lab:

        @app.post("/api/rehearse")
        def run_lab():
            scenario = read_input({"scenario"})["scenario"]
            if scenario not in ("clean", "overcharge", "heavy", "slow", "outage"):
                return jsonify("Invalid scenario"), 422
            if not lock.acquire(blocking=False):
                return jsonify("A rehearsal is running"), 409
            try:
                report = rehearse(create_app, scenario)
                decisions.labels(report["verdict"]).inc()
                return report
            finally:
                lock.release()

    return app


def main():
    host = os.getenv("HOST", "127.0.0.1")
    port = int(os.getenv("PORT", "8080"))
    app = create_app(
        os.getenv("RELEASE", "local"),
        os.getenv("DRILL_FAULT", ""),
        lab=host == "127.0.0.1",
    )
    server = create_server(
        app, host=host, port=port, threads=8, max_request_body_size=8192
    )
    stopping = threading.Event()

    def stop(*_):
        app.config["READY"] = False
        stopping.set()

    signal.signal(signal.SIGINT, stop)
    signal.signal(signal.SIGTERM, stop)
    thread = threading.Thread(target=server.run, daemon=True)
    thread.start()
    print(f"ParcelGuard Python listening on http://{host}:{port}", flush=True)
    while thread.is_alive() and not stopping.wait(0.5):
        pass
    if not stopping.is_set():
        raise RuntimeError("HTTP server stopped unexpectedly")
    time.sleep(3)  # Allow readiness to fail before draining requests.
    server.close()
    thread.join(timeout=5)


if __name__ == "__main__":
    main()
