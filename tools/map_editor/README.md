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

## What lies underneath

| Layer | From |
| --- | --- |
| openstreetmap | areas and names of schools, hospitals, parks, parking and so on, made by `tools/make_places.py` out of the [Geofabrik file for South India](https://download.geofabrik.de/asia/india/) |
| contours | the ground as the game has it: a thin line every 2 m, a thick one every 10 m, in metres above the sea |
| satellite | only if you have a tile package (`.tpkx`) of your own: start once with `--picture <file>`. It is read where it lies, only on your computer, for checking against. It is never copied, and its place is remembered in `build/`, which git ignores |

## Which pictures

Yours, or ones whose licence allows open data to be drawn from them. **Not Google, Esri or Bing.** For streets and outlines of houses, the [OpenStreetMap editor](https://www.openstreetmap.org/edit) may show Bing and Esri; what you correct there comes into the game with the next map data. Pictures stay in your browser and never go into the repository.

## Into the game

```bash
python3 tools/map_editor/serve.py <Mangalore-OSS repo> <map work folder>
```

Then the button *Build the city* appears. It takes about a minute. The map work folder (downloads of OpenStreetMap, Google Open Buildings, Copernicus and tree heights) is not public yet, so for now the owner of the project builds the city. A pull request with only `data/corrections.geojson` is complete.
