# The city data

Made by `tools/make_city.py` from open data. **Licence: [Open Database Licence (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/1-0/)**, not MIT. Whoever passes on a changed version of this data does so under the same licence and names these sources:

| Source | What for | Licence |
| --- | --- | --- |
| [Mangaluru in 3D, Mangalore OSS](https://github.com/Mangalore-OSS/Mangalore-OSS.github.io) | the main road: buildings, lamps, poles, walls, trees, crossings, widths, heights of the road | MIT, Copyright (c) 2026 Mangalore OSS contributors |
| © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors | streets, water, buildings. The names in the game are made up after the real ones: `data/names.json` | ODbL 1.0 |
| [Google Open Buildings](https://sites.research.google/gr/open-buildings/) | most outlines of buildings | CC BY 4.0 or ODbL 1.0; used under ODbL |
| [GEM-15 v1.1](https://developers.google.com/earth-engine/datasets/catalog/projects_climate-and-sustainability_assets_gem-15_v1_1), made by Google | heights of the bare ground, 15 m, joined with the measured heights of the main road | CC BY 4.0 |
| [Tree heights by Meta and the World Resources Institute](https://registry.opendata.aws/dataforgood-fb-forests/) | where trees stand and how high | CC BY 4.0 |

**Changed:** outlines made simpler, sources moved onto each other, gaps filled. **Invented or estimated:** many heights of buildings, colours, styles, which houses have shops, plants under the trees, trees in the south where nobody measured any.

`streets.json` is only for the [map editor](../../tools/map_editor/README.md). What is corrected by hand stands in `data/corrections.geojson`, under the same licence.

`buildings.json`, `footpaths.json`, `net.json` (lanes and junctions), `things.json`, `heights.bin` (ground, 4 m grid), `ground.bin` (a picture with the distance to the next street, house and water), `city.json`. Metres; x east, y north; zero is 12.87586 N, 74.8450592 E.

**Roads only, for now.** `only_roads` in `city.json` hides houses, trees, poles, footpaths, kerbs and dividers until the roads are right (`ONLY_ROADS` in `tools/make_city.py`). They are still made and stay in the files.

**What is recorded and what is not.** Width: recorded by Mangalore OSS on 14.6 km. Elsewhere it is worked out from the nearest recorded piece of the same street, or else from the recorded middle of its kind, and never wider than the room between the houses. Lines on the road (`dash`, and the white edge in `scripts/ground.gdshader`) are painted by rule on every street after IRC:35. They do **not** show what is really painted there.
