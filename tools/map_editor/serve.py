#!/usr/bin/env python3
"""Map editor: put the city right by hand, seen from above.

    python3 tools/map_editor/serve.py [<Mangalore-OSS repo> <map work folder>] [--picture <file.tpkx>]

Opens http://127.0.0.1:8765 in the browser. Needs only Python. What you change is saved to data/corrections.geojson, never into the map data itself.
With the two folders the button "Build the city" runs tools/make_city.py. Only this computer can reach the page; reference pictures stay in your browser.
--picture shows a tile package that you have on this computer, to check against. It is read where it lies, never copied, and only its place is remembered, in build/, which git ignores."""
import json, os, re, struct, subprocess, sys, threading, webbrowser, zipfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(os.path.dirname(HERE)); FILE = os.path.join(ROOT, 'data/corrections.geojson')
PORT = int(os.environ.get('PORT', 8765)); ARGS = sys.argv[1:]; NOTE = os.path.join(ROOT, 'build/editor-picture.txt'); PIC = ARGS.pop(ARGS.index('--picture') + 1) if '--picture' in ARGS[:-1] else open(NOTE).read().strip() if os.path.exists(NOTE) else ''; BUILD = [a for a in ARGS if os.path.isdir(a)][:2]; job = {'text': '', 'runs': False}
READ = {f'/city/{n}': os.path.join(ROOT, 'data/city', n) for n in ('streets.json', 'places.json', 'buildings.json', 'things.json', 'city.json', 'conflicts.json', 'heights.bin')} | {'/city/rules.json': os.path.join(ROOT, 'data/rules.json'), '/city/report.json': os.path.join(ROOT, 'build/audit/report.json'), '/rules': os.path.join(HERE, 'rules.html')} | {'/': os.path.join(HERE, 'index.html'), '/editor.js': os.path.join(HERE, 'editor.js')}

class Package: # an Esri tile package: a zip that is not compressed, with 128 x 128 tiles in each bundle
    def __init__(self, path):
        self.path, self.at = path, {}
        with zipfile.ZipFile(path) as z, open(path, 'rb') as f:
            root = json.loads(z.read('root.json')); assert root['spatialReference'].get('latestWkid', 3857) == 3857 and root['tileInfo']['rows'] == 256, 'not a web map package'
            for i in z.infolist():
                m = re.fullmatch(r'tile/L(\d+)/R([0-9a-f]+)C([0-9a-f]+)\.bundle', i.filename)
                if m and not i.compress_type: f.seek(i.header_offset + 26); self.at[int(m[1]), int(m[2], 16), int(m[3], 16)] = i.header_offset + 30 + sum(struct.unpack('<HH', f.read(4)))
        self.top = max(k[0] for k in self.at)
    def tile(self, z, y, x):
        o = self.at.get((z, y & ~127, x & ~127))
        if o is None: return None
        with open(self.path, 'rb') as f:
            f.seek(o + 64 + 8 * ((y & 127) * 128 + (x & 127))); v = struct.unpack('<Q', f.read(8))[0]; f.seek(o + (v & (1 << 40) - 1)); return f.read(v >> 40) or None
pack = None
if PIC:
    try: pack = Package(PIC); os.makedirs(os.path.dirname(NOTE), exist_ok=True); open(NOTE, 'w').write(os.path.abspath(PIC))
    except Exception as e: print('The picture cannot be opened:', PIC, repr(e))

def build():
    job.update(text='', runs=True)
    p = subprocess.Popen(['uv', 'run', '-q', os.path.join(ROOT, 'tools/make_city.py'), *map(os.path.abspath, BUILD)], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, cwd=ROOT)
    for l in p.stdout: job['text'] += l
    job.update(runs=False); job['text'] += 'Done. Start the game to see it.\n' if p.wait() == 0 else 'It stopped with a mistake, see above.\n'

RULES = os.path.join(ROOT, 'data/rules.json')
def rules(d): # checks them and writes one rule on one line
    kinds = {'road', 'kerb', 'footpath', 'divider', 'house', 'wall', 'drain', 'tree', 'lamp'}; ids = [r['id'] for r in d['rules']]; good = lambda v: isinstance(v, (int, float)) and not isinstance(v, bool) and 0 <= v <= 50
    if len(set(ids)) < len(ids): raise ValueError('two rules have the same id')
    for r in d['rules']:
        if r['what'] not in kinds or r['to'] not in kinds | {'ground'} or r['what'] == r['to'] or not re.fullmatch(r'[a-z0-9-]+', r['id']) or not isinstance(r['on'], bool): raise ValueError('this rule is not complete: ' + str(r.get('says')))
        if not good(r.get('min', r.get('max'))): raise ValueError('metres are missing, or not between 0 and 50: ' + str(r.get('says')))
    for b in d['build'].values():
        if not all(good(v) for v in (b['value'] if isinstance(b['value'], list) else [b['value']])): raise ValueError('a number is missing: ' + b['says'])
    if not d['build']['lamp_every']['value'] >= 5: raise ValueError('lamps nearer than 5 m to each other')
    j = lambda v: json.dumps(v, ensure_ascii=False)
    return '{\n "about": ' + j(d['about']) + ',\n "build": {\n' + ',\n'.join(f'  {j(k)}: {j(v)}' for k, v in d['build'].items()) + '\n },\n "rules": [\n' + ',\n'.join('  ' + j(r) for r in d['rules']) + '\n ]\n}\n'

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
        if self.path == '/picture': return self.say(200, json.dumps({'top': pack.top if pack else 0}).encode())
        m = re.fullmatch(r'/picture/(\d+)/(\d+)/(\d+)', self.path)
        if m: t = pack and pack.tile(*map(int, m.groups())); return self.say(200, t, 'image/jpeg' if t[:2] == b'\xff\xd8' else 'image/png') if t else self.say(204)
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
        if self.path == '/rules':
            try: d = json.loads(body); text = rules(d)
            except Exception as e: return self.say(400, json.dumps({'error': str(e) or repr(e)}).encode())
            with open(RULES + '.new', 'w') as o: o.write(text)
            os.replace(RULES + '.new', RULES); return self.say(200, b'{}')
        if self.path == '/build' and len(BUILD) == 2 and not job['runs']: job['runs'] = True; threading.Thread(target=build, daemon=True).start(); return self.say(200, b'{}')
        self.say(404)

if __name__ == '__main__':
    s = ThreadingHTTPServer(('127.0.0.1', PORT), H); print(f'Map editor: http://127.0.0.1:{PORT}   Ctrl+C ends it')
    if not os.environ.get('QUIET'): threading.Timer(.5, webbrowser.open, [f'http://127.0.0.1:{PORT}']).start()
    try: s.serve_forever()
    except KeyboardInterrupt: pass
