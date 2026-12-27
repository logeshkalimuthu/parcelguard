import io
import unittest
from contextlib import redirect_stdout

from app import create_app
from lab import local_server
from verify import check, passed


class APITests(unittest.TestCase):
    def setUp(self):
        self.app = create_app()
        self.app.testing = True
        self.client = self.app.test_client()

    def test_quote_and_metrics(self):
        parcel = {"to": "DEL", "grams": 30000, "service": "express"}
        reply = self.client.post("/api/quote", json=parcel)
        self.assertEqual(reply.status_code, 200)
        self.assertEqual(reply.json["totalPaise"], 170864)
        metrics = self.client.get("/metrics").text
        self.assertIn('parcel_quotes_total{outcome="ok",release="local"} 1.0', metrics)
        self.assertIn("parcel_python_threads", metrics)

    def test_input_errors(self):
        for body, status in [
            ("{}", 400),
            ("{}{}", 400),
            (" " * 2100 + "{}", 413),
            ('{"grams":true,"to":"DEL","service":"express"}', 422),
            ('{"x":1}', 400),
        ]:
            with self.subTest(body=body[:25]):
                response = self.client.post(
                    "/api/quote", data=body, content_type="application/json"
                )
                self.assertEqual(response.status_code, status)
        self.assertEqual(self.client.post("/api/quote", data="{}").status_code, 415)

    def test_readiness_and_production_isolation(self):
        self.assertEqual(self.client.get("/readyz").status_code, 200)
        self.app.config["READY"] = False
        self.assertEqual(self.client.get("/readyz").status_code, 503)
        self.assertEqual(self.client.get("/healthz").status_code, 200)
        self.assertIn("Content-Security-Policy", self.client.get("/api/info").headers)
        self.assertNotIn(
            "/api/rehearse", [rule.rule for rule in self.app.url_map.iter_rules()]
        )

    def test_unavailable_wrong_and_malformed(self):
        with local_server(self.app) as url:
            self.assertFalse(passed(check(url, "preview", "wrong")))
        self.assertFalse(passed(check(url, "active")))

        def malformed(environ, start_response):
            start_response("200 OK", [("Content-Type", "application/json")])
            return [b"oops"]

        with local_server(malformed) as url:
            self.assertFalse(passed(check(url, "active")))

    def test_rehearsals(self):
        client = create_app(lab=True).test_client()
        for scenario, verdict in [
            ("clean", "promoted"),
            ("heavy", "rolled back"),
            ("overcharge", "blocked"),
            ("outage", "blocked"),
            ("slow", "blocked"),
        ]:
            with self.subTest(scenario=scenario), redirect_stdout(io.StringIO()):
                result = client.post("/api/rehearse", json={"scenario": scenario}).json
                self.assertEqual(result["verdict"], verdict)
                if verdict != "promoted":
                    self.assertEqual(result["serving"], "blue")
                    self.assertTrue(result["recovered"])
                if scenario == "heavy":
                    self.assertTrue(passed(result["preview"]))
                    self.assertFalse(result["active"][-1]["pass"])
        self.assertEqual(
            client.post("/api/rehearse", json={"scenario": "unknown"}).status_code, 422
        )
