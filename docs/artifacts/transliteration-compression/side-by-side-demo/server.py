#!/usr/bin/env python3
"""Local side-by-side typing pad: previous full engine vs final compact shadow engine."""
import argparse
import json
import os
import re
import sys
import threading
import time
import webbrowser
from concurrent.futures import ProcessPoolExecutor
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = Path(os.environ.get("NEPTYPE_REPO_ROOT", HERE.parents[3])).resolve()
SHARED_PY = ROOT / "shared/python"
PAGE = HERE / "index.html"
REPORT = Path(os.environ.get("NEPTYPE_DEMO_REPORT", HERE.parent / "report.html"))
WORD_RE = re.compile(r"[A-Za-z]+")

PACK_BYTES = os.environ.get("NEPTYPE_DEMO_PACK_BYTES", "11001534")
PACK_ID = os.environ.get(
    "NEPTYPE_DEMO_PACK_ID",
    "50051e166812f02f0be0b4c6912e68ff5a9d2565fb189ba436b6fdfd538211b7",
)
VARIANTS = [
    {
        "id": "previous",
        "name": "Previous engine",
        "size": "287.29 MB pack + 17.59 MB model · ~305 MB",
        "desc": "Original full engine with production pack and shipped character model",
        "library": os.environ["NEPTYPE_DEMO_OLD_LIB"],
        "data_dir": os.environ["NEPTYPE_DEMO_OLD_DATA"],
        "env": {},
    },
    {
        "id": "new",
        "name": "New compact engine",
        "size": "42.70 MiB data stack",
        "desc": "Guarded 11 MB core + LEX2 lexicon + SPEL1 speller + strict reranker + sentence join",
        "library": os.environ["NEPTYPE_DEMO_NEW_LIB"],
        "data_dir": os.environ["NEPTYPE_DEMO_NEW_DATA"],
        "env": {
            "NEPTYPE_SHADOW_PACK_BYTES": PACK_BYTES,
            "NEPTYPE_SHADOW_PACK_ID": PACK_ID,
            "NEPTYPE_STRICT_BEAM": "64",
            "NEPTYPE_SPELLER_SHARED": "3",
        },
    },
]
DICT_DIR = os.environ["NEPTYPE_DEMO_DICT"]

_engine = None


def _init_engine(variant_id):
    global _engine
    variant = next(v for v in VARIANTS if v["id"] == variant_id)
    clean = {k: v for k, v in os.environ.items() if not k.startswith("NEPTYPE_")}
    os.environ.clear()
    os.environ.update(clean)
    os.environ["NEPTYPE_ENGINE_LIBRARY"] = variant["library"]
    os.environ["NEPTYPE_DICTIONARY_DIR"] = DICT_DIR
    os.environ["NEPTYPE_DATA_DIR"] = variant["data_dir"]
    os.environ.update(variant["env"])
    sys.path.insert(0, str(SHARED_PY))
    from neptype_engine import Engine

    _engine = Engine()


def _suggestions(token, mode, fallback):
    if not token or not token.isascii():
        return fallback
    try:
        cands = _engine.candidates(token.lower(), mode)
    except Exception:
        cands = fallback
    out, seen = [], set()
    for c in cands:
        if c not in seen:
            seen.add(c)
            out.append(c)
    return out[:24]


def _type_engine(job):
    text, mode, choice = job
    t0 = time.time()
    try:
        result = _engine.document(text, mode, choice=choice)
    except Exception:
        result = _engine.document(text, mode)
    token = result.get("token", "")
    return {
        "output": result.get("output", ""),
        "token": token,
        "token_start": result.get("token_start"),
        "token_length": result.get("token_length"),
        "candidates": _suggestions(token, mode, result.get("candidates", [])),
        "ms": round((time.time() - t0) * 1000, 1),
    }


def _convert_engine(job):
    text, mode = job
    t0 = time.time()
    out = _engine.document(text, mode)["output"]
    tokens, seen = [], set()
    for match in WORD_RE.finditer(text):
        word = match.group(0)
        key = word.lower()
        if key in seen:
            continue
        seen.add(key)
        tokens.append({"roman": word, "cands": _engine.candidates(key, mode)[:5]})
    return {"output": out, "tokens": tokens, "ms": round((time.time() - t0) * 1000, 1)}


_pools = {}
_init_done = False
_lock = threading.Lock()


def start_pools():
    global _init_done
    with _lock:
        if _init_done:
            return
        import multiprocessing as mp

        context = mp.get_context("spawn")
        for variant in VARIANTS:
            _pools[variant["id"]] = ProcessPoolExecutor(
                max_workers=1,
                mp_context=context,
                initializer=_init_engine,
                initargs=(variant["id"],),
            )
        _init_done = True


def compare(text, mode):
    start_pools()
    futures = {v["id"]: _pools[v["id"]].submit(_convert_engine, (text, mode)) for v in VARIANTS}
    return {vid: future.result(timeout=45) for vid, future in futures.items()}


def type_both(text, mode, choices):
    empty = {
        v["id"]: {
            "output": "",
            "token": "",
            "token_start": None,
            "token_length": None,
            "candidates": [],
            "ms": 0.0,
        }
        for v in VARIANTS
    }
    if not text:
        return empty
    start_pools()
    futures = {
        v["id"]: _pools[v["id"]].submit(_type_engine, (text, mode, choices.get(v["id"])))
        for v in VARIANTS
    }
    return {vid: future.result(timeout=45) for vid, future in futures.items()}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def cors(self):
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")

    def json(self, code, obj):
        body = json.dumps(obj, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.cors()
        self.end_headers()
        self.wfile.write(body)

    def file(self, path):
        try:
            data = path.read_bytes()
        except OSError:
            self.send_response(404)
            self.end_headers()
            return
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.cors()
        self.end_headers()
        self.wfile.write(data)

    def do_OPTIONS(self):
        self.send_response(204)
        self.cors()
        self.end_headers()

    def do_GET(self):
        path = self.path.split("?", 1)[0]
        if path in ("/", "/side-by-side", "/index.html"):
            return self.file(PAGE)
        if path in ("/report.html", "/transliteration-compression-report.html"):
            return self.file(REPORT)
        if path == "/api/health":
            return self.json(200, {"ok": True, "variants": [v["id"] for v in VARIANTS]})
        self.send_response(404)
        self.end_headers()

    def do_POST(self):
        path = self.path.split("?", 1)[0]
        if path not in ("/api/compare", "/api/type"):
            self.send_response(404)
            self.end_headers()
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
            body = json.loads(self.rfile.read(length).decode())
            mode = int(body.get("mode", 0))
            mode = 0 if mode not in (0, 2) else mode
            if path == "/api/type":
                text = str(body.get("text", ""))[:200000]
                raw = body.get("choices") if isinstance(body.get("choices"), dict) else {}
                choices = {
                    v["id"]: raw.get(v["id"])
                    if isinstance(raw.get(v["id"]), str) and raw.get(v["id"])
                    else None
                    for v in VARIANTS
                }
                return self.json(
                    200,
                    {"ok": True, "variants": VARIANTS, "results": type_both(text, mode, choices)},
                )
            text = str(body.get("text", ""))[:1500]
            if not text.strip():
                return self.json(200, {"ok": True, "variants": VARIANTS, "results": {}})
            return self.json(
                200,
                {"ok": True, "variants": VARIANTS, "results": compare(text, mode)},
            )
        except Exception as error:
            return self.json(400, {"ok": False, "error": f"{type(error).__name__}: {error}"})


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8792)
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--open", action="store_true")
    args = parser.parse_args()
    start_pools()
    server = ThreadingHTTPServer((args.host, args.port), Handler)
    url = f"http://{args.host}:{args.port}/"
    print("NepType side-by-side studio:", url, flush=True)
    if args.open:
        threading.Thread(target=lambda: (time.sleep(0.5), webbrowser.open(url)), daemon=True).start()
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
