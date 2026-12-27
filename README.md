<p align="center"><img src="art/logo.png" alt="KM, Kudla Motors" width="640"></p>

<p align="center">An open-source driving game set in Mangaluru. Free to download, play, change and share.</p>

![An auto-rickshaw in the traffic](docs/pictures/auto.jpg)

**State: pre-alpha 0.1.0, 25 December 2026.** The first version with the city in it. Things are missing, look wrong or break. There are no jobs, money or missions yet.

## Download

**[Get the newest version](https://github.com/DocMonster7/KudlaMotors/releases)** for Windows or Linux (64 bit): unpack the zip and start `KudlaMotors`. Nothing to install. It needs a graphics chip with Vulkan.

- **Windows** may warn about an unknown publisher, because the program is not signed: *More info*, then *Run anyway*. So far it was only tried on Linux with Wine, not on a real Windows PC. Tell us in an [issue](https://github.com/DocMonster7/KudlaMotors/issues) how it runs.
- **Linux:** if it does not start, make it executable: `chmod +x KudlaMotors.x86_64`.

## What is in it

- **The middle of Mangaluru, about 2.7 by 4.2 km,** made from open map data: 190 km of streets and lanes with names close to the real ones (98 km of them have traffic), hills, 20,343 buildings, 22,000 trees, street lamps, poles, walls.
- **The traffic of a whole year.** A model of every road runs beside the game: how much drives where depends on the hour, the weekday, holidays, school, the month and the rain of 2025. It is fitted to counts of seven roads and three junctions of the real city. `N` goes on by an hour, `Shift+N` by a day.
- **Vehicles follow Indian traffic law:** keep left, stop on red, turn left on red after giving way, the bigger road and whoever comes from the right first, the roundabout first, stop for people on a crossing. They follow each other as measured in Chennai. Four junctions have working lights. Hit a car and it is knocked away.
- **Buses:** city, express and state buses on 14 lines, as many as were counted in 2018. They stop at the bus stops, where pupils, hospital workers and others wait, get on and get off.
- **People** walk on footpaths and beside the kerb, more at noon than at night, fewer in the rain, and cross at the zebra crossings. They fall, get up and walk on. No gore.
- **20 kinds of vehicles in their real size,** each drives differently: auto-rickshaw, buses, lorries, cars, motorbike, scooter. Every vehicle in the traffic can be taken over when it stands.
- **Every vehicle is one of its own:** 5,350 stand in a list (`data/vehicles/register.csv`) with make, model, colour and number plate, white for private, yellow for hire, green for electric. The makes are made up. No number can belong to a real vehicle: each has an I or an O in its letters, which India never gives out.
- **The sides of the main roads:** kerb, a covered drain with openings for the rain water every 30 m at most (IRC:SP:50-2013), then parking for cars and bikes (IRC:SP:12-2015). A parked vehicle can be taken with E. Which places are taken is invented.
- **No houses for now:** one wall stands where they begin, at least 5 m behind the kerb of a main road. The houses are still in the data (`godot -- --everything` shows them) and come back with better models.
- **100,000 people live here,** all made up: each has a home, work or school, a way to get there (on foot, by bus, on a two-wheeler, by car, in an auto) and a plan for the day, on working days, Saturdays, Sundays and holidays, with rain or without. How many go how far and with what is worked out from the Census of 2011; who does what at which hour is assumed. Far away somebody is one line in a table; near you those who really pass there are drawn, among strangers who only drive or walk through.
- **Follow somebody** with `P` through the whole day: out of the door, to the bus stop, into the bus, to work and home again. While they are on the way the clock goes as fast as a real one, because walking takes as long as it takes; `N` goes on to when they leave next, `E` brings you back to yourself.
- **Everybody has papers:** while you follow somebody you see their city card with a photo, their driving licence and the registration (RC), insurance and smoke test of what they drive (`I` hides them). Some have run out, as in life. Everybody who drives has a vehicle with a number of its own. All numbers are made up so that none can belong to anybody real.
- **Everybody grows older.** Children are born, go to school, to college or to work, people retire at 60 and die, as often as the life table and the family survey for the towns of Karnataka say: about 1,280 births and 700 deaths a year among 100,000 people. Children are smaller, old people have grey hair and walk more slowly.
- **People come and go:** about 3,900 move into the city in a year, to work, to study, to marry or with the family, and about 3,500 move away. How many come is from the census of Mangaluru.
- **Evenings and weekends:** families go out to eat together and to the cinema, friends meet, some go to clubs on Friday and Saturday until after midnight, and on Sunday some leave the city for the day. Small children never go without a grown-up, nobody under 21 goes to a club, and nobody drives home from one. Restaurants, bars and cinemas stand where OpenStreetMap has them; their names are not in the game.
- **Nobody needs to play:** `godot -- --watch=10 --speed=2` goes from one inhabitant to the next for ten minutes, twice as fast, and writes down how many pictures a second the computer makes. `--evening --date=2025-03-07` shows a Friday evening. `--inside --date=2025-03-09` looks from the side into autos and cars while families go out for lunch on a Sunday.
- **Day and night:** a day lasts 48 minutes; windows, shops, street lamps and the lamps of every vehicle come on; brake lamps too.
- **The city remembers:** stop and go on later, and it is as you left it: day and hour, the traffic of every road, the vehicles and people near you, the traffic lights, the vehicle you drove and those you took and left somewhere. It is saved once a minute and when you leave, in `user://city.cfg`. While the game is closed the city stands still. *Begin a new city* on the start screen goes back to the first day; what you put up in build mode stays.
- **Build mode:** put your own houses, streets, trees and shops into the city. They are solid, and still there next time.
- A **test track** to try the vehicles.

| | |
| --- | --- |
| ![A street in the afternoon](docs/pictures/street.jpg) | ![The city from above](docs/pictures/above.jpg) |
| ![Evening traffic](docs/pictures/evening.jpg) | ![Shops at night](docs/pictures/night.jpg) |
| ![Build mode](docs/pictures/build.jpg) | ![On a scooter, with the info display](docs/pictures/info.jpg) |

![The 20 kinds of vehicles](docs/pictures/vehicles.jpg)

**What is real and what is invented:** where streets, buildings and most trees stand is real map data. The look of the houses, their colours, all shop names, the traffic and the people are invented. Many heights of buildings are estimates.

## Keys

| Key | What it does |
| --- | --- |
| W A S D | walk, or drive, brake, reverse and steer |
| Shift | run |
| E or F | get in, get out (the vehicle has to stand) |
| Mouse or arrow keys | look round |
| Mouse wheel | camera nearer or farther |
| Space | handbrake |
| G | horn |
| R | upright again; with Space held, or on foot, back to the start |
| C | from above |
| 1 to 9, 0 | straight into the auto, car, bus, mini lorry, taxi, large family car, hatchback, sedan, police car, ambulance. Van, box lorry, motorbike and scooter are parked at the start |
| **F3** | **info display: pictures a second (FPS), average, 1 % low, 0.1 % low, memory, traffic, position** |
| B | build mode: left click builds, right click takes away, Q and E change the piece, R turns it |
| N | an hour later; while you follow somebody: on to when they leave |
| I | while you follow somebody: their papers on or off |
| P | follow somebody through the day, again for somebody else; E goes back to yourself |
| T | test track, and back to the city |
| F1 or H | hide the help |
| **M** | **big map**: drag, wheel to zoom, right click to mark a place |
| Esc | pause: map, settings, credits, all keys |

A gamepad should work too (triggers and left stick); nobody has tried it yet.

## Known problems

- No view from inside the vehicles yet.
- Short stutters now and then. Measured at 1600 x 900 while driving: about 170 pictures a second on a GeForce GTX 1650 Max-Q and about 90 on the graphics inside a Ryzen 7 5800HS; the slowest hundredth is near 55 and 40.
- Traffic has no lights at night. At busy junctions there can be a queue. How fast people really drive in Mangaluru nobody has measured; the speeds are a guess.
- People walk through lamp posts, and dogs and crows only stand there.
- Edges of footpaths are rough in places.
- Rain is only a word on the screen so far. Restaurants, clubs and cinemas are only places at the street until there are buildings. Passengers can be seen in autos, cars and buses and on two-wheelers, but not a small child who is carried. Farther than 50 m away the windows of a car are dark, from 60 m those of a bus. The people in a bus sit still, and those one sees inside are not the same ones who wait at the stop.
- Inhabitants go in and out through the wall, as long as there are no houses with doors. Fewer of them take the bus than in the census, because only 14 lines are in the game.

## Work on it

1. Get [Godot 4.8](https://godotengine.org/download).
2. Open this folder in it and press F5, or run `godot --path .`

| Part | Where |
| --- | --- |
| A vehicle: weight, power, gears, wheels, shape | `data/vehicles/<name>.json`, no code |
| How vehicles drive, with any number of wheels from three | `scripts/vehicle.gd` |
| The city, loaded in squares round the player | `scripts/city.gd`, data in `data/city/` |
| Fronts of houses and the ground, drawn by the graphics chip | `scripts/facade.gdshader`, `scripts/ground.gdshader` |
| Traffic, people on foot | `scripts/traffic.gd`, `scripts/crowd.gd`, `scripts/person.gd` |
| Build mode, info display, day and night | `scripts/builder.gd`, `scripts/info.gd`, `scripts/day.gd` |
| The test track | `scripts/track.gd` |
| How a road gets its shape: middle, width, corners, lines | `tools/roads.py`, used by `tools/make_city.py` |
| Map data into game data | `tools/make_city.py`. **When the map grows, run it again (one minute) and the game grows with it** |
| **Map editor**: put streets, houses, trees and heights right from above | `python3 tools/map_editor/serve.py`, [how it works](tools/map_editor/README.md) |
| Checks | `GODOT=/path/to/godot tests/run.sh`, or only a part: `drive`, `people`, `city` |
| How much traffic, when and where, and the traffic lights | `data/traffic/rules.json` with the source of every number, then `uv run tools/traffic.py`. In the game: `scripts/flow.gd`, `scripts/signals.gd` |
| Who lives here, what they do all day and how they travel | `data/traffic/people.json` with the source of every number, then `uv run tools/inhabitants.py`. In the game: `scripts/inhabitants.gd`, `scripts/follow.gd`, `scripts/papers.gd`, `scripts/watch.gd`. A whole year of everybody: `tests/year.gd` |
| Is the traffic as it should be? | `GODOT=... tests/audit_traffic.sh 1 120`: 120 random places, days and hours in the running game |
| **A quick tour of all main roads** (about 3 minutes): checks the traffic without a window, then takes a picture every 80 m and at each fault, with the data of the game beside it | `GODOT=... tools/tour.sh`, then open `build/tour/index.html`. `--real`: one long drive in the window, a picture every 25 seconds. `--drive-myself` only takes the pictures |
| Rules for streets, houses and trees | `data/rules.json`. On the files: `uv run tests/check_rules.py` |
| The same in the running game | `GODOT=... tests/audit.sh 1 150 && uv run tests/audit.py`: goes to 150 random places, measures what is drawn there and takes pictures. **Look at `build/audit/sheet-*.jpg`** before you say that something is right. Another first number, other places. Needs a graphics card and `gamescope` |

Plans: [ROADMAP.md](ROADMAP.md).

## Licence and credits

The code is under the [MIT licence](LICENSE). **Map data provider: [Mangalore OSS](https://github.com/Mangalore-OSS/Mangalore-OSS.github.io)**, from their project Mangaluru in 3D. Streets and other map data: **© OpenStreetMap contributors**. The city data in `data/city/` is under the [Open Database Licence](data/city/README.md), and some models are under CC BY 4.0 or CC0. All credits: [CREDITS.md](CREDITS.md).
