#!/usr/bin/env python3
"""سرو کردن نسخه وب بیلدشده DateTime با fallback مسیرهای عمیق به index.html.

استفاده:
    python3 tool/serve_web.py [port]
"""
import http.server
import os
import sys

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8080
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "build", "web")


class SpaHandler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=ROOT, **kwargs)

    def send_head(self):
        requested = self.translate_path(self.path)
        if not os.path.exists(requested):
            base = os.path.basename(requested)
            if "." not in base:
                self.path = "/index.html"
        return super().send_head()

    def end_headers(self):
        if self.path.endswith("flutter_service_worker.js") or self.path.endswith("index.html"):
            self.send_header("Cache-Control", "no-cache")
        super().end_headers()


if __name__ == "__main__":
    if not os.path.isfile(os.path.join(ROOT, "index.html")):
        print("خروجی وب موجود نیست؛ ابتدا flutter build web --release را اجرا کنید.")
        sys.exit(1)
    http.server.ThreadingHTTPServer(("0.0.0.0", PORT), SpaHandler).serve_forever()
