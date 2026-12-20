
#!/usr/bin/env python3

import json
import logging
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from datetime import datetime, timezone

HOST = "127.0.0.1"
PORT = 8000
REQUEST_TIMEOUT = 10

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(message)s",
)


class WebAppHandler(BaseHTTPRequestHandler):

    def setup(self):
        super().setup()
        self.connection.settimeout(REQUEST_TIMEOUT)

    def send_json(self, status, payload):
        body = json.dumps(payload).encode("utf-8")

        self.send_response(status)
        self.send_header(
            "Content-Type",
            "application/json; charset=utf-8"
        )
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        try:
            if self.path in ("/", "/health"):
                self.send_json(200, {
                    "status": "ok",
                    "service": "webapp",
                    "timestamp": datetime.now(
                        timezone.utc
                    ).isoformat(),
                })
            else:
                self.send_json(404, {
                    "status": "error",
                    "message": "Not found",
                })

        except (BrokenPipeError, ConnectionResetError):
            logging.warning(
                "Client disconnected: %s",
                self.client_address[0]
            )

    def log_message(self, format_string, *args):
        logging.info(
            "%s - %s",
            self.client_address[0],
            format_string % args,
        )


class StableHTTPServer(ThreadingHTTPServer):
    daemon_threads = True
    request_queue_size = 64
    allow_reuse_address = True


def main():
    server = StableHTTPServer((HOST, PORT), WebAppHandler)

    logging.info("Webapp listening on %s:%s", HOST, PORT)

    try:
        server.serve_forever(poll_interval=0.5)
    except KeyboardInterrupt:
        logging.info("Webapp shutting down")
    finally:
        server.server_close()


if __name__ == "__main__":
    main()

