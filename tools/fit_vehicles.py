"""After tools/import_vehicles.py: writes the measures of the models (build/vehicles.json) into data/vehicles/<id>.json. How it drives stays as it was.
Names of makes and models are made up, near to real ones. Run: python3 tools/fit_vehicles.py"""
import json
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent; D = ROOT / "data/vehicles"
NAMES = {"hatchback": ("Hondo", "Breo", "Small hatchback"), "compact": ("Renolt", "Dustar", "Compact SUV"), "sedan": ("Hondo", "Citi", "Sedan"), "taxi": ("Hondo", "Citi Cab", "Taxi"), "saloon": ("Toyola", "Corola", "Old sedan"),
 "wagon": ("Toyola", "Corola Estate", "Estate car"), "minivan": ("Maroti", "Omnee", "Small van"), "car": ("Toyola", "Kalya", "Family car"), "mpv": ("Toyola", "Innovo", "Large family car"), "auto": ("Bajoj", "RE Kompact", "Auto-rickshaw"),
 "scooter": ("Hondo", "Vareo", "Scooter"), "bike": ("Hiro", "Splendid", "Motorbike"), "lorry": ("Mahendro", "Bolaro Pickup", "Mini lorry"), "van": ("Mahendro", "Bolaro Box", "Delivery van"), "truck": ("Eyeshare", "Pro 3000", "Box lorry"),
 "ambulance": ("Farce", "Travellor", "Ambulance"), "police": ("Maroti", "Vitaro", "Police car"), "bus": ("Ashoka Layland", "Wiking", "City bus"), "bus-express": ("Ashoka Layland", "Cheeta", "Express bus"), "bus-state": ("Tatta", "Starbuzz", "State bus")}
FROM = {"mpv": "wagon", "truck": "tanker"} # new kinds drive like these
CAMERA = {"mpv": [7.2, 2.9], "truck": [9.6, 3.9], "van": [7.0, 3.2], "lorry": [6.8, 2.9], "bus": [12.6, 4.6], "bus-express": [14.2, 4.9], "bus-state": [14.4, 4.9]}
MASS = {"mpv": (1800, 100000), "truck": (5500, 92000), "compact": (1250, 77000), "car": (1050, 65000), "lorry": (1500, 47000)} # kg, watts, about as the real kind
def text(d):
    out = []
    for k, v in d.items(): out.append(f' "{k}": ' + ("[\n" + ",\n".join("  " + json.dumps(x) for x in v) + "\n ]" if k in ("wheels", "solid") else json.dumps(v, ensure_ascii=False)))
    return "{\n" + ",\n".join(out) + "\n}\n"
info = json.loads((ROOT / "build/vehicles.json").read_text())
for id, (make, model, name) in NAMES.items():
    f = D / f"{id}.json"; d = json.loads((f if f.exists() else D / f"{FROM[id]}.json").read_text()); q = info.get(id)
    d = {"name": name, "make": make, "type": model, **{k: v for k, v in d.items() if k not in ("name", "make", "type")}}
    if q:
        L, W, H = q["size"]; d["size_m"] = q["size"]; d["size_like"] = q["like"]; d["source"] = "size: about as the real kind; all other numbers are chosen for the game; wheel places from the model"
        front = [w for w in d["wheels"] if w["at"][1] < 0][0]; back = [w for w in d["wheels"] if w["at"][1] > 0][0]; flags = lambda w: {k: w[k] for k in ("steers", "drives", "handbrake") if k in w}; new = []
        for w in q["wheels"]:
            old = flags(front if w["at"][1] < 0 else back)
            if id in ("bike", "scooter"): x = {"at": [-.17, w["at"][1]], "radius": w["radius"], "width": .1, **old}; new += [{**x, "part": w["part"], "middle": True}, {**x, "at": [.17, w["at"][1]], "hidden": True}]
            else: new.append({**w, **old})
        if id not in ("bike", "scooter", "auto"): # left and right exactly alike, or it pulls to one side
            for axle in ([w for w in new if w["at"][1] < 0], [w for w in new if w["at"][1] > 0]):
                x = round(sum(abs(w["at"][0]) for w in axle) / len(axle), 3); y = round(sum(w["at"][1] for w in axle) / len(axle), 3); r = round(sum(w["radius"] for w in axle) / len(axle), 3)
                for w in axle: w["at"] = [x if w["at"][0] > 0 else -x, y]; w["radius"] = r
        d["wheels"] = new; z = [w["at"][1] for w in new]; d["centre_of_mass"] = [0, d["centre_of_mass"][1], round((min(z) + max(z)) / 2 + (max(z) - min(z)) * (.12 if id == "auto" else -.04), 3)]
        if id not in ("bike", "scooter", "auto"):
            z0 = max(.2, q["low"]); mid = H * .55; a, b, cw = q["cab"]; d["solid"] = [[W, round(mid - z0, 3), L, 0, round((mid + z0) / 2, 3), 0], [round(min(W, cw), 3), round(H - mid, 3), round(b - a, 3), 0, round((H + mid) / 2, 3), round((a + b) / 2, 3)]]
        d["model"] = {"file": f"res://models/vehicles/{id}.glb", "picture": f"res://models/vehicles/{id}.png"}
        if id in CAMERA: d["camera"] = CAMERA[id]
        if id in MASS: d["mass_kg"], d["power_w"] = MASS[id]
    f.write_text(text(d))
for id in ("coupe", "tanker"): (D / f"{id}.json").unlink(missing_ok=True)
