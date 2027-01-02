#!/usr/bin/env python3
"""Local typing pad server for the compressed-core NepType experiment.

Serves a static HTML pad and calls the real Rust engine through shared/python/neptype_engine.py.
All engine state is local; the server binds 127.0.0.1 only.
"""
import argparse, json, os, sys, threading, time, webbrowser
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = Path(os.environ.get('NEPTYPE_REPO_ROOT', HERE.parents[3])).resolve()
sys.path.insert(0, str(ROOT / 'shared/python'))
from neptype_engine import Engine, EngineError

_engine = None
def main():
    global _engine
    ap = argparse.ArgumentParser()
    ap.add_argument('--port', type=int, default=8793)
    ap.add_argument('--host', default='127.0.0.1')
    ap.add_argument('--open', action='store_true')
    args = ap.parse_args()
    _engine = Engine()
    class H(BaseHTTPRequestHandler):
        def log_message(self, *a): pass
        def _headers(self, code, ctype, length):
            self.send_response(code)
            self.send_header('Content-Type', ctype)
            self.send_header('Content-Length', str(length))
            self.send_header('Cache-Control', 'no-store')
            self.end_headers()
        def _json(self, code, obj):
            b = json.dumps(obj, ensure_ascii=False).encode('utf8')
            self._headers(code, 'application/json; charset=utf-8', len(b))
            self.wfile.write(b)
        def do_GET(self):
            path = self.path.split('?', 1)[0]
            if path in ('/', '/index.html'):
                data = (HERE / 'index.html').read_bytes()
                self._headers(200, 'text/html; charset=utf-8', len(data))
                self.wfile.write(data)
            elif path == '/api/health':
                self._json(200, {
                    'ok': True,
                    'dictionary_id': _engine.dictionary_id,
                    'pack_bytes': os.environ.get('NEPTYPE_SHADOW_PACK_BYTES'),
                    'pack_id': os.environ.get('NEPTYPE_SHADOW_PACK_ID'),
                })
            else:
                self.send_response(404); self.end_headers()
        def do_POST(self):
            if self.path.split('?', 1)[0] != '/api/type':
                self.send_response(404); self.end_headers(); return
            try:
                n = int(self.headers.get('Content-Length', '0'))
                body = json.loads(self.rfile.read(n).decode('utf8'))
                text = str(body.get('text', ''))[:200000]
                mode = int(body.get('mode', 0))
                if mode not in (0, 2): mode = 0
                choice = body.get('choice')
                if not isinstance(choice, str) or not choice: choice = None
                t0 = time.time()
                try:
                    r = _engine.document(text, mode, choice=choice)
                except Exception:
                    r = _engine.document(text, mode)
                self._json(200, {
                    'ok': True,
                    'output': r['output'],
                    'token': r['token'],
                    'token_start': r['token_start'],
                    'token_length': r['token_length'],
                    'candidates': r['candidates'],
                    'ms': round((time.time() - t0) * 1000, 1),
                })
            except Exception as e:
                self._json(400, {'ok': False, 'error': f'{type(e).__name__}: {e}'})
    url = f'http://{args.host}:{args.port}/'
    print('NepType compressed-core typing pad:', url, flush=True)
    print(f'engine dictionary id: {_engine.dictionary_id}', flush=True)
    if args.open:
        threading.Timer(0.4, lambda: webbrowser.open(url)).start()
    srv = ThreadingHTTPServer((args.host, args.port), H)
    try: srv.serve_forever()
    except KeyboardInterrupt: pass
if __name__ == '__main__':
    main()
