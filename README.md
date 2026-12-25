# Kudla Motors

An open-source driving game set in Mangaluru. Free to download, play, change and share.

**State, 25 December 2026: a prototype of the driving.** There is a test track with an auto-rickshaw, a small car and a city bus, people on foot who fall over and get up again, houses and coconut palms. The track is invented. The city is not in it yet, and there are no jobs, money or missions.

## Play it

1. Get [Godot 4.8](https://godotengine.org/download).
2. Open this folder in it and press F5, or run `godot --path .`

| Key | What it does |
| --- | --- |
| W A S D or arrows | drive, brake, reverse, steer |
| Space | handbrake |
| 1 2 3 | auto, car, bus |
| C | view from above |
| R | upright again; with Space held, back to the start |

A gamepad should work too (triggers and left stick); nobody has tried it yet.

## How it is built

| Part | Where |
| --- | --- |
| A vehicle: weight, power, gears, wheels, shape | `data/vehicles/<name>.json`, no code |
| How vehicles drive, with any number of wheels from three | `scripts/vehicle.gd` |
| People: walking, falling, getting up | `scripts/person.gd` |
| The test track, houses, palms | `scripts/track.gd` |
| Colours and shapes of the cartoon look | `scripts/style.gd` |
| Checks | `GODOT=/path/to/godot tests/run.sh` |

The aim for the city: streets, buildings and trees are built from the open map data each time, so the game grows with the map.

Vehicles dent, people bounce and get up. No gore.

## Licence and credits

The code is under the [MIT licence](LICENSE). **Map data provider: [Mangalore OSS](https://github.com/Mangalore-OSS/Mangalore-OSS.github.io)**, from their project Mangaluru in 3D. All credits: [CREDITS.md](CREDITS.md).
