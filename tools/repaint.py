"""The express bus and the state bus: our own city bus (tools/make_vehicles.py) in other colours. Their size stands in data/vehicles/.   python3 tools/repaint.py"""
import json, os, struct
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'models', 'vehicles'); b = open(f'{D}/bus.glb', 'rb').read()
n = struct.unpack('<I', b[12:16])[0]; g = json.loads(b[20:20 + n]); rest = b[20 + n:]
lin = lambda h: [(lambda c: ((c + .055) / 1.055) ** 2.4 if c > .04 else c / 12.92)(int(h[i:i + 2], 16) / 255) for i in (0, 2, 4)] + [1]
for name, new in {'bus-express': {'2b7fc4': 'e07a2c', 'f6efdc': 'fbf6ea', 'e9c446': 'f4efe2', '1f5f95': '8a3d12'}, 'bus-state': {'2b7fc4': 'b3262b', 'f6efdc': 'dfe2e4', 'e9c446': 'c9ced2', '1f5f95': '6d1417'}}.items():
    q = json.loads(json.dumps(g)); done = 0
    for m in q['materials']:
        k = m['name'].split('.')[0]
        if k in new: m['name'] = new[k]; m['pbrMetallicRoughness']['baseColorFactor'] = lin(new[k]); done += 1
    j = json.dumps(q, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4)
    open(f'{D}/{name}.glb', 'wb').write(struct.pack('<4sII', b'glTF', 2, 20 + len(j) + len(rest)) + struct.pack('<I4s', len(j), b'JSON') + j + rest); print(name, done, 'colours')
