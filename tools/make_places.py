# /// script
# dependencies = ["shapely"]
# ///
"""Areas and landmarks for finding one's way in the map editor -> data/city/places.json. Not used by the game.
And where one can go in the evening -> data/city/evening.json, for tools/inhabitants.py: only what it is and where, no names.

    uv run tools/make_places.py <map work folder>

In: geofabrik/area.json, our area cut out of https://download.geofabrik.de/asia/india/ (© OpenStreetMap contributors, ODbL). Names only of public places, never of homes, shops or offices."""
import json, os, sys
from shapely.geometry import shape
LO, LA, MX, MY = 74.8450592, 12.87586, 108530, 110620; ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KIND = {'school': 'learn', 'kindergarten': 'learn', 'college': 'learn', 'university': 'learn', 'education': 'learn', 'hospital': 'hospital', 'clinic': 'hospital', 'place_of_worship': 'worship', 'religious': 'worship', 'parking': 'parking', 'park': 'green', 'garden': 'green', 'pitch': 'green', 'playground': 'green', 'recreation_ground': 'green', 'sports_centre': 'green', 'track': 'green', 'cemetery': 'green', 'wood': 'green', 'scrub': 'green', 'grassland': 'green', 'water': 'water', 'wetland': 'water', 'commercial': 'trade', 'retail': 'trade', 'mall': 'trade', 'marketplace': 'trade', 'industrial': 'trade', 'railway': 'public', 'bus_station': 'public', 'train_station': 'public', 'station': 'public', 'police': 'public', 'fire_station': 'public', 'townhall': 'public', 'courthouse': 'public', 'library': 'public', 'post_office': 'public', 'public_building': 'public', 'fuel': 'public', 'museum': 'public', 'cinema': 'public', 'construction': 'bare', 'residential': 'homes'}
out = []
for f in json.load(open(sys.argv[1] + '/geofabrik/area.json'))['features']:
    p = f['properties']; g = shape(f['geometry']); w = [p[k] for k in ('amenity', 'leisure', 'natural', 'railway', 'shop', 'tourism', 'building', 'landuse') if p.get(k) in KIND]
    if not w or g.geom_type == 'LineString' or (w[0] == 'residential' and 'building' in p): continue
    k = KIND[w[0]]; name = p.get('name:en') or p.get('name') or ''
    if k == 'homes' or w[0] in ('clinic', 'commercial', 'industrial', 'construction', 'retail') or 'office' in p: name = ''
    if g.geom_type == 'Point' and not name and k != 'parking': continue
    for q in getattr(g, 'geoms', [g]):
        c = [q.coords[0]] if q.geom_type == 'Point' else q.simplify(.000004).exterior.coords[:-1]
        out.append([k, name, [round(v, 1) for x, y in c for v in ((x - LO) * MX + 1.5, (y - LA) * MY + 3)]])
out.sort(key=lambda o: ['homes', 'trade', 'bare'].index(o[0]) if o[0] in ('homes', 'trade', 'bare') else 9)
json.dump({'about': 'Made by tools/make_places.py for the map editor. © OpenStreetMap contributors, ODbL 1.0', 'places': out}, open(ROOT + '/data/city/places.json', 'w'), separators=(',', ':'), ensure_ascii=False); print(len(out), 'places')
GO = {'restaurant': 'eat', 'fast_food': 'eat', 'cafe': 'eat', 'food_court': 'eat', 'ice_cream': 'eat', 'bar': 'bar', 'pub': 'bar', 'nightclub': 'bar', 'cinema': 'film'}; go = {k: [] for k in ('eat', 'bar', 'film')}
for f in json.load(open(sys.argv[1] + '/geofabrik/area.json'))['features']:
    k = GO.get(f['properties'].get('amenity'))
    if k: c = shape(f['geometry']).centroid; go[k].append([round((c.x - LO) * MX + 1.5, 1), round((c.y - LA) * MY + 3, 1)])
json.dump({'about': 'Made by tools/make_places.py. © OpenStreetMap contributors, ODbL 1.0', **{k: sorted(v) for k, v in go.items()}}, open(ROOT + '/data/city/evening.json', 'w'), separators=(',', ':')); print({k: len(v) for k, v in go.items()})
