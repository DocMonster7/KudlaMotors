# Roadmap

Order decided on 25 December 2026: models first, then the city as a sandbox, game mechanics last.

| Stage | What | State |
| --- | --- | --- |
| 0. Prototype | Test track, first vehicles, people who fall and get up | done |
| 1. Models | Vehicles, people, houses, plants, street things in one cartoon look | first round done, goes on |
| 2. City | All streets there are data for, loaded piece by piece; new map data goes in with one command | done, needs polish |
| 3. Living street | Traffic, people on footpaths and crossings, day and night | first version done |
| 4. Inside | First-person view with the inside of every vehicle | next |
| 5. Driving | Each vehicle gets its own character: lean, brakes, gears, sound | later |
| 6. Polish | Lights on the traffic, signals, rain, animals that move, smoother footpaths, settings for weak PCs | later |
| 7. Game mechanics | Planned only when the sandbox stands | last |

## Look

- Cartoon, like Motor Town or The Simpsons: round, chunky shapes, a little too big wheels and heads, flat bright colours, few small details.
- A fictional city on the real street plan. People wear everyday modern clothes: T-shirts, shirts, jeans, shorts, dresses, hoodies, work clothes. No ethnic costume, no stereotypes.
- No real brands, shop names or logos.

## Models

Numbers are how often a thing stands in the map data.

| Group | First | Later |
| --- | --- | --- |
| Vehicles | auto, hatchback, city bus, scooter | motorbike, sedan, SUV, van, mini lorry, lorry |
| People | one man and one woman with bones; walk, run, stand, sit, drive, get up | teens, children, older people; hair, clothes and colours to mix; driver, police, shopkeeper |
| Buildings (915) | wall, window, balcony, shutter, shop front and roof pieces that fit together | landmarks by hand |
| Street | street light (287), line pole (244), kerb and footpath, zebra crossing (45), wall (201), hoarding (170) | transformer (13), bus shelter (4), auto stand (3), signals (5), drains, benches, signs |
| Plants | broad tree (1,173), palm (484) | fine-leaved tree (141), rain tree (121), banyan (72), banana, bushes, grass |

## Where models come from

Free and open ones first: the [Godot Asset Store](https://store.godotengine.org) (MIT, CC0), then Sketchfab (only CC BY or CC0, with credit). What we do not find we make ourselves. Nothing with NC, ND or "royalty free" only, because this repository is public.

## Rules for a model

- Made in Blender, saved as `.blend` (source) and `.glb` (game), sizes in metres, front along -Z in Godot.
- Moving parts are separate and named: `wheel_fl`, `door_l`, `steering`.
- Colours come from one shared small palette, so that many models can be drawn together.
- Triangles, first guess, to be measured: vehicle 5,000, person 3,000, tree 1,000, street thing 500. A lighter version for far away.
- Every free model we take stands in `CREDITS.md` with its source and licence.
