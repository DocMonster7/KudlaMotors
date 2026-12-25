# Map editor

Put the city right by hand, seen from above.

```bash
python3 tools/map_editor/serve.py
```

It opens in your browser at `http://127.0.0.1:8765`. Only Python is needed, and only your own computer can reach it.

1. **Choose your source** on the right: from where you know what you draw, and the date. Nothing can be drawn without it.
2. **Load a reference picture**, for example your own drone photo from straight above. Press *Line up*, click a point in the picture and then the same point on the map. Two pairs are enough, four or more also correct a slanted picture.
3. **Draw.** Tools on the left, each with its key. `Enter` ends a street or a house, `Del` takes something away, `Ctrl+Z` undoes, the right mouse button moves the map, the wheel zooms.
4. **Save.** The changes go into `data/corrections.geojson`. The map data itself is never touched, so your work stays when newer map data comes in.

| Tool | For |
| --- | --- |
| Choose, move | drag corners, change width, name, kind, one-way, height. Double-click a line for a new corner |
| Street, House, Tree, Street lamp, Traffic signal, Zebra crossing | add what is missing |
| Height | say how high above the sea a place is; the ground around it follows |

The grey streets with a dark middle line are the main road measured by Mangalore OSS. They cannot be changed here.

## Overlaps

Key `O`. Shows, street by street, the houses and trees that stood in the way of a street or its kerb. The streets where most was cut come first. One answer counts for the whole street:

| Key | Answer |
| --- | --- |
| `1` | The street is right: cut the houses |
| `2` | The street is too wide: opens Widths at this place |
| `3` | Put the trees 1 m beside the kerb, where there is room |
| `4` | Leave the trees out |
| `D` | Take away one whole house. Click it first |
| `→` `←` | Next street, back |

At the end of the panel two buttons answer for all streets that are left. Until you decide, houses stay cut and trees stay away. After "Build the city" the game shows it.

## Rules

The button **Rules** opens a page with every rule for the city: switch one off, change its metres, add one ("a tree at least 2 m from a lamp"). Beside each stands how the last check in the game went. Some rules are only measured, the page says which: the builder does not follow a new number there by itself. Save, build the city, run `tests/audit.sh`.

## Widths of the streets

Key `W`. The editor goes from place to place along the streets, about every 120 m, and shows the live satellite map of Esri with the edges that the game has now.

1. Click the left and the right edge of the road, or drag them. Are both lines right already? Then click nothing: it is saved as `looked`, not as `clicked`. Holding the key down does nothing.
2. `Space`: right, next place. `X`: trees or shadow hide it. Arrow keys: skip, back. Each place is saved at once.

| Colour | Means |
| --- | --- |
| yellow | width by rule, nobody has looked |
| green | read from the picture |
| blue | main road, measured by Mangalore OSS |
| pink | the two edges you are setting |

- **The edge is where the asphalt ends**, not the footpath and not the earth beside it. A road with a divider that has a line for each side: measure one side, from the divider to the outer edge.
- **Start here** in the list: one place for each big street and 40 small ones. From these the city builder learns: a street that nobody read takes the width of the same street elsewhere, or else the middle width of its kind once at least 5 streets of that kind were read.
- **Test** in the list: 15 places of the main road whose width is known. The editor says how far you were off, so we know how good the readings are. They do not change the city.
- Between two readings the width goes over evenly, and the street moves to the middle of its two edges.
- One dot of the picture is 0.29 m, so a width is good to about half a metre at best. It is saved as `estimated`, with the date of the picture.

## What lies underneath

| Layer | From |
| --- | --- |
| openstreetmap | areas and names of schools, hospitals, parks, parking and so on, made by `tools/make_places.py` out of the [Geofabrik file for South India](https://download.geofabrik.de/asia/india/) |
| contours | the ground as the game has it: a thin line every 2 m, a thick one every 10 m, in metres above the sea |
| esri live | the live map *World Imagery* of Esri, straight from their server. Nothing of it is saved |
| satellite | only if you have a tile package (`.tpkx`) of your own: start once with `--picture <file>`. It is read where it lies, only on your computer, for checking against. It is never copied, and its place is remembered in `build/`, which git ignores |

## Which pictures

Yours, or ones whose licence allows open data to be drawn from them. **Not Google or Bing.** Esri allows to draw by hand from its **live** map *World Imagery* and to share the result ([Esri World Imagery Uses Permitted](https://www.arcgis.com/home/item.html?id=8e90a00a0a6845a49262e0b756f57a10)); the tool Widths uses that one. A tile package that was downloaded is only for checking. For streets and outlines of houses, the [OpenStreetMap editor](https://www.openstreetmap.org/edit) may show Bing and Esri; what you correct there comes into the game with the next map data. Pictures stay in your browser and never go into the repository.

## Into the game

```bash
python3 tools/map_editor/serve.py <Mangalore-OSS repo> <map work folder>
```

Then the button *Build the city* appears. It takes about a minute. The map work folder (downloads of OpenStreetMap, Google Open Buildings, GEM-15 and tree heights) is not public yet, so for now the owner of the project builds the city. A pull request with only `data/corrections.geojson` is complete.
