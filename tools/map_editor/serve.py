#!/usr/bin/env python3
"""Map editor: put the city right by hand, seen from above.

    python3 tools/map_editor/serve.py [<Mangalore-OSS repo> <map work folder>]

Opens http://127.0.0.1:8765 in the browser. Needs only Python. What you change is saved to data/corrections.geojson, never into the map data itself.
With the two folders the button "Build the city" runs tools/make_city.py. Only this computer can reach the page; reference pictures stay in your browser."""
import json, os, re, subprocess, sys, threading, webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(os.path.dirname(HERE)); FILE = os.path.join(ROOT, 'data/corrections.geojson')
PORT = int(os.environ.get('PORT', 8765)); BUILD = [a for a in sys.argv[1:3] if os.path.isdir(a)]; job = {'text': '', 'runs': False}
READ = {f'/city/{n}': os.path.join(ROOT, 'data/city', n) for n in ('streets.json', 'buildings.json', 'things.json', 'city.json', 'heights.bin')} | {'/': os.path.join(HERE, 'index.html'), '/editor.js': os.path.join(HERE, 'editor.js')}

def build():
    job.update(text='', runs=True)
    p = subprocess.Popen(['uv', 'run', '-q', os.path.join(ROOT, 'tools/make_city.py'), *map(os.path.abspath, BUILD)], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, cwd=ROOT)
    for l in p.stdout: job['text'] += l
    job.update(runs=False); job['text'] += 'Done. Start the game to see it.\n' if p.wait() == 0 else 'It stopped with a mistake, see above.\n'

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def ours(self): # another web page in the same browser must not read or write here
        return self.headers.get('Host') in (f'127.0.0.1:{PORT}', f'localhost:{PORT}') and self.headers.get('Origin') in (None, f'http://127.0.0.1:{PORT}', f'http://localhost:{PORT}')
    def say(self, code, body=b'', kind='application/json'):
        self.send_response(code); self.send_header('Content-Type', kind); self.send_header('Content-Length', str(len(body))); self.send_header('Cache-Control', 'no-store'); self.end_headers(); self.wfile.write(body)
    def do_GET(self):
        if not self.ours(): return self.say(403)
        if self.path == '/corrections': return self.say(200, open(FILE, 'rb').read() if os.path.exists(FILE) else b'{"type":"FeatureCollection","features":[]}')
        if self.path == '/build': return self.say(200, json.dumps(job | {'can': len(BUILD) == 2}).encode())
        f = READ.get(self.path)
        if not f or not os.path.exists(f): return self.say(404)
        self.say(200, open(f, 'rb').read(), 'text/html; charset=utf-8' if f.endswith('html') else 'text/javascript; charset=utf-8' if f.endswith('js') else 'application/octet-stream' if f.endswith('bin') else 'application/json')
    def do_POST(self):
        n = int(self.headers.get('Content-Length') or 0)
        if not self.ours() or self.headers.get('Content-Type') != 'application/json' or n > 50_000_000: return self.say(403)
        body = self.rfile.read(n)
        if self.path == '/corrections':
            try: d = json.loads(body); fs = d['features']; assert d['type'] == 'FeatureCollection' and all(re.fullmatch(r'c-[a-z0-9]+', f['properties']['id']) and f['properties']['kind'] and f['properties']['action'] and f['properties']['source'] for f in fs)
            except Exception as e: return self.say(400, json.dumps({'error': repr(e)}).encode())
            head = {'type': 'FeatureCollection', 'about': 'Corrections made by hand with tools/map_editor, used by tools/make_city.py. Open Database Licence 1.0, like the rest of the city data.'}
            with open(FILE + '.new', 'w') as o: o.write(json.dumps(head, ensure_ascii=False)[:-1] + ', "features": [\n' + ',\n'.join(json.dumps(f, ensure_ascii=False) for f in fs) + '\n]}\n')
            os.replace(FILE + '.new', FILE); return self.say(200, json.dumps({'saved': len(fs)}).encode())
        if self.path == '/build' and len(BUILD) == 2 and not job['runs']: job['runs'] = True; threading.Thread(target=build, daemon=True).start(); return self.say(200, b'{}')
        self.say(404)

if __name__ == '__main__':
    s = ThreadingHTTPServer(('127.0.0.1', PORT), H); print(f'Map editor: http://127.0.0.1:{PORT}   Ctrl+C ends it')
    if not os.environ.get('QUIET'): threading.Timer(.5, webbrowser.open, [f'http://127.0.0.1:{PORT}']).start()
    try: s.serve_forever()
    except KeyboardInterrupt: pass
