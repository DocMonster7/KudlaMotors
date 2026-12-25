# Help build Kudla Motors

Everybody is welcome, also without programming. Found a mistake or have an idea? [Write an issue](https://github.com/DocMonster7/KudlaMotors/issues). For a mistake in the game, press **F3** first and add a screenshot: it shows the place and the speed.

## Rules

1. **The owner approves every pull request.** Nothing goes into the main version without that.
2. **One pull request, one thing:** one vehicle, one street, one change.
3. **Only what may be passed on.** Code under MIT. Models, sounds and pictures under CC0, MIT or CC BY, with a line in [CREDITS.md](CREDITS.md): title, maker, link, licence. Nothing with NC or ND, nothing under a licence that forbids handing the files on, nothing "found on the internet".
4. **Nothing copied from Google Maps, Street View or Esri pictures,** and no data drawn over them. See [Map](#a-correction-to-the-map).
5. **No real brands, logos or shop names,** and no private people: no names, faces, telephone numbers or number plates.
6. **The city is fictional, its people are ordinary.** Modern everyday clothes, no costumes, no stereotypes, nothing that mocks a group, a faith or a language.
7. **Real and invented stay apart.** What is on the map must really stand there. Everything made up belongs into the game, not into the map data.
8. **Every change to the map names its source and date** and says how it is known:

| Word | Use it when |
| --- | --- |
| `measured` | with a tape on the street, or read from two or more places |
| `mapped` | taken from a map that allows it |
| `estimated` | by eye, or from one picture |

An honest "estimated" is better than a wrong "measured".

9. **Work made with AI is welcome.** Say so in the pull request and name the model. A person has to have tried it in the game before sending it, and answers for it.

## How to add something

### A vehicle

No code needed. Copy a file in `data/vehicles/`, for example `car.json`, and change it: weight, power, gears, wheels, model, sound. The model is a `.glb` in metres, in `models/vehicles/`. Wheels are separate parts with a name. Write in `source` where the numbers come from.
Try it with `godot --path . -- --track --vehicle=<name>`, then run the checks `drive` and `people`: they find every vehicle by themselves.

### A house or another piece for build mode

A `.glb` in metres in `models/city/`, with its name in the list `MORE` in `scripts/builder.gd`. Few colours, few triangles: about 500 for a small thing, up to 5,000 for a house.

### A sound

`.ogg` or `.wav` in `sounds/`, short, without voices of real people.

### A correction to the map

The files in `data/city/` are **made by a program** (`tools/make_city.py`). Do not change them by hand: the next run would throw it away.

- **Streets, names, outlines of buildings:** correct them in [OpenStreetMap](https://www.openstreetmap.org). Its editor has pictures from above that you may use *there*. From there they come into the game, and everybody else gains too.
- **Measured things on the main road:** [Mangalore OSS](https://github.com/Mangalore-OSS/Mangalore-OSS.github.io), who provide that data.
- **What OpenStreetMap does not have** (lanes, signals, heights, trees): [write an issue](https://github.com/DocMonster7/KudlaMotors/issues) for now, with place, source and date. An editor for it is planned in #7.

The map data is under the [Open Database Licence](data/city/README.md), not MIT.

### Mods

Planned in #13: a folder with own vehicles, houses and sounds that works without programming. Mods will bring no scripts, so that a downloaded one cannot harm anybody's computer.

### Code

[Godot 4.8](https://godotengine.org/download), GDScript. README.md says which part stands where. Keep to the way the file is written, and say in a comment *why*, not *what*. A new addon only if its licence allows it and it saves more than it costs; ask in an issue first.

## Before you send it

```bash
GODOT=/path/to/godot tests/run.sh        # everything
GODOT=/path/to/godot tests/run.sh drive  # or a part: drive, people, city
```

GitHub runs the same checks on every pull request and builds the game for Windows and Linux, so that everybody can try the change before it goes in: open "Checks and builds" in the pull request, then "Summary", and look at the foot of the page.

Titles begin with `[game]`, `[map]`, `[model]`, `[fix]` or `[docs]`. The form for the text comes by itself. "Not checked" is a good answer; saying that something works when nobody tried it is not.
