"""The web server of the word update tests, on the Mac. It prints its port, then serves

    /updates/...    the files of the folder it was given, as neptype.com does
    /headers        the headers of the request, and a cookie
    /redirect       another address, which answers 200
    /status/N       that status, with an answer
    /size/N         N bytes            /gzip/N   N bytes, compressed
    /endless        an answer without an end; /sent says how much of the last one was taken
    /silent         no answer          /slow     one byte a second
"""
import gzip
import json
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

FOLDER = Path(sys.argv[1])
sent = {"bytes": 0, "over": False}
asked = []


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def answer(self, body, status=200, **headers):
        self.send_response(status)
        for name, value in headers.items():
            self.send_header(name.replace("_", "-"), value)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        kind, _, rest = self.path[1:].partition("/")
        if kind == "updates":
            asked.append(self.path)
            file = FOLDER / rest
            self.answer(file.read_bytes()) if file.is_file() else self.answer(b"no such file", 404)
        elif kind == "asked":
            self.answer(json.dumps(asked).encode())
        elif kind == "headers":
            self.answer(json.dumps(dict(self.headers.items())).encode(), Set_Cookie="person=1; Path=/; Max-Age=9999")
        elif kind == "redirect":
            self.answer(b"moved", 302, Location="/size/5")
        elif kind == "status":
            self.answer(b"" if rest == "204" else b"answer", int(rest))
        elif kind == "size":
            self.answer(b"a" * int(rest))
        elif kind == "gzip":
            self.answer(gzip.compress(b"a" * int(rest)), Content_Encoding="gzip")
        elif kind == "endless":
            sent.update(bytes=0, over=False)
            self.send_response(200)
            self.end_headers()
            try:
                while True:
                    self.wfile.write(b"a" * 1024)
                    sent["bytes"] += 1024
            except OSError:
                sent["over"] = True
        elif kind == "sent":
            self.answer(json.dumps(sent).encode())
        elif kind == "silent":
            time.sleep(30)
        elif kind == "slow":
            self.send_response(200)
            self.end_headers()
            try:
                for _ in range(30):
                    self.wfile.write(b"a")
                    self.wfile.flush()
                    time.sleep(1)
            except OSError:
                pass


server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
server.daemon_threads = True
print(server.server_address[1], flush=True)
server.serve_forever()
