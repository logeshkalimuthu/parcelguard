"""Run isolated loopback servers and switch their WSGI route for the local demo."""

from contextlib import contextmanager
from threading import Thread

from werkzeug.serving import WSGIRequestHandler, make_server

from verify import check, passed


class SilentRequests(WSGIRequestHandler):
    def log_request(self, *args, **kwargs):
        pass


@contextmanager
def local_server(application):
    server = make_server("127.0.0.1", 0, application, request_handler=SilentRequests)
    thread = Thread(
        target=server.serve_forever, kwargs={"poll_interval": 0.02}, daemon=True
    )
    thread.start()
    try:
        yield f"http://127.0.0.1:{server.server_port}"
    finally:
        server.shutdown()
        thread.join()
        server.server_close()


def rehearse(create_app, scenario: str) -> dict:
    blue = create_app("blue")
    green = create_app("green", fault=scenario)
    current = blue

    def router(environ, start_response):
        return current(environ, start_response)

    with local_server(green) as preview, local_server(router) as active:
        report = {
            "serving": "blue",
            "verdict": "blocked",
            "active": None,
            "recovered": False,
        }
        report["preview"] = check(preview, "preview", "green")
        if passed(report["preview"]):
            current = green
            report["active"] = check(active, "active", "green")
            if passed(report["active"]):
                report.update(serving="green", verdict="promoted")
                return report
            current = blue
            report["verdict"] = "rolled back"

        report["recovered"] = passed(check(active, "active", "blue"))
        if not report["recovered"]:
            report["verdict"] = "recovery failed"
        return report
