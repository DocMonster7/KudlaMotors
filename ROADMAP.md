# Roadmap

Plan of 25 December 2026 for January to June 2027. **An accurate map comes first, then things to drive for.** Months are aims, not promises.

## What this game is

It has two aims:

1. **A driving sandbox.** You sit at the wheel, with a whole region to drive in.
2. **A simulation: a living city.** It runs by itself, also when the player does nothing. People go to work and school, buses keep their times, goods are carried, jams come and go. The player is one of many in it, not the one it turns round.

**For the driving:** port, factories, farms, shops, banks and festivals are there so that there is something to drive, and a reason to go. You do not run a company from menus: you sit at the wheel. A farm is a place where you load areca nut, not a table of numbers.

- **Real:** streets, ground, coast, rivers, where things stand, 1:1. Nothing invented on the road.
- **Made up:** every name, person, company and bank, and the story.

## How big it gets

| | Now | Dakshina Kannada | Udupi, maybe later |
| --- | --- | --- | --- |
| Area | 11 km² | 4,856 km², about 430 times as much | 3,586 km² |
| Streets in OpenStreetMap | 190 km | 7,900 km | 7,600 km |
| of them big ones (trunk to tertiary) | 60 km | 3,550 km | 2,650 km |
| Houses in OpenStreetMap | the game has 20,300, most from Google Open Buildings | 47,000, far from all | 14,500, far from all |

Counted in the OpenStreetMap file of Geofabrik, 25 December 2026. Nobody can measure that by hand, so there are three levels of detail:

| Level | Where | How |
| --- | --- | --- |
| **A. By hand** | middle of Mangaluru, port, airport, landmarks | widths read from the picture, houses and junctions looked at |
| **B. Checked** | the towns and the main roads between them | built by program, a person looks at the most doubtful places |
| **C. By program** | villages, fields, hills, forest | from open data only. Every guessed width is marked as a guess |

A place can go up a level at any time.

## Six months

| Month | Aim | Done when |
| --- | --- | --- |
| **January** | **Streets of the city.** Widths of the big streets, junctions, kerbs, lanes. Roads lie properly in the ground. Trial: does the game stay steady 50 km from its middle? | all 396 places on big streets are read; typical error on known streets is under 1 m |
| **February** | **City complete.** Small streets and alleys, what each building is, landmarks, signals, parking. The map grows to all of Mangaluru, with the land of port and airport | 300 buildings chosen by chance are looked at and the mistakes counted |
| **March** | **All of Dakshina Kannada** at level C: ground, streets, houses, rivers, the whole coast and the sea. Main roads and towns begin to go up to level B | one can drive from the coast to the foot of the Ghats without a gap |
| **April** | **Places to go.** Port with ships that come and go, airport with planes that land and leave, fishing harbour, factories, farms with their real crops, tourist places. View from inside the vehicles | one can drive into each of them |
| **May** | **Reasons to drive.** Carry goods between port, factories, farms and shops; buses, taxis, autos, airport trips. Money: pay, fuel, repairs, prices; a bank with savings and a loan for the next vehicle | one can start with an auto and work up to a lorry |
| **June** | **The year.** Calendar, seasons, monsoon with wet roads, harvest times, festivals and tourist season with their traffic. First chapter of the story | one year can be played through |

**If time runs short,** this goes first: story, then tourism, then banking beyond a simple loan. The map does not get cut.

## The living city

Added on 27 December 2026. The aim is decided; the steps below are a proposal, and which month each belongs to is not decided yet.

| | Today | Aim |
| --- | --- | --- |
| Traffic | the amount on every road is worked out all the time, for the whole city. Single vehicles exist only near the player and are forgotten behind them | a vehicle has an owner, a start and an end to its trip, also where nobody looks |
| People | as many as belong to the place and hour, near the player only | they live somewhere, and go to work, school, shops and home again |
| Buses | as many as were counted, near the player only | each bus runs its line all day, with the same passengers from stop to stop |
| Goods | none | shops use things up, lorries bring new ones from port, factories and farms |
| Time | hour, weekday, holiday, school and rain change the traffic. Every start of the game begins on 4 March again | the city is saved and goes on where it was |

| Step | What | Done when |
| --- | --- | --- |
| **1. Memory** | the city is saved and loaded: date, vehicles, what the player did | one can stop and go on, and finds the city as it was |
| **2. Inhabitants** | made-up people with a home, a day and a way to travel. Far away they are only a line in a table, near the player they are drawn | one person can be followed for a whole day |
| **3. Buses and trips** | every bus and every trip exists in the whole city, not only near the player | the counted roads still carry as much as was counted |
| **4. Goods** | things are used up, ordered and carried. If the player does not take a job, somebody else does | a shop that runs empty is filled again without the player |
| **5. Things that happen** | breakdowns, road works, heavy rain, festivals, with what follows from them | a closed road sends the traffic another way, and it comes back afterwards |
| **6. Watching** | a mode without a player: follow a person, a bus or a lorry, and let time run faster | one can watch a day without touching anything |

**The test for all of it:** the city runs a week with nobody playing. Nobody is stuck for good, everybody comes home, no goods vanish or come from nothing, and the traffic still fits the counts.

- **Real:** how many people and vehicles, at which hour, where a source says so. **Made up:** every single person. No data about real people is used.
- It has to run on weak PCs too, so far away only what matters is worked out, not how it looks.

## What belongs to each part

| Part | First | Later |
| --- | --- | --- |
| **Port and shipping** | the big port in the north and the old one in the city; ships as a timetable for goods: containers, coal, timber, fertiliser, coffee, cashew | boats and ferries one steers oneself |
| **Airport** | on its hill with its real runway and approach road; passengers and freight | nothing planned for flying |
| **Industry** | cashew, fish, roof tiles, fertiliser, fuel: what goes in, what comes out, which vehicle carries it | |
| **Farming** | areca nut, coconut, cashew, rubber, paddy, banana: where they really grow, harvest by season | tractors, field work |
| **Economy and bank** | pay, fuel, repairs, loan | prices that move with season and supply |
| **Seasons** | dry season, monsoon, cooler months; light and plants change | floods and landslides that close roads |
| **Festivals** | buffalo races (about November to April), Dasara, temple, mosque and church feasts: decoration, crowds, closed roads, extra trips | |
| **Tourism** | beaches, temples, hills, viewpoints; tourists as passengers | |
| **Story** | one first chapter, told through trips | more chapters |

Festivals and faith are shown with respect and never as a joke. Someone who knows them reads that part before it goes in.

## After June: maybe Udupi

The same programs can build it. It begins only when Dakshina Kannada is good.

## Biggest risks

- **A city that runs by itself** can also go wrong by itself: jams that never end, shops that stay empty. That is why it is tested for a week without a player.
- **Size.** At today's density the district would be nearly 4 GB of map data. Countryside is emptier, but data has to become smaller and load faster.
- **Distance.** Far from the middle of the map, positions get imprecise and vehicles can shake. That is tried out in January, before anything is built on it.
- **Heights on hills** are good to 2 to 3 m only, away from measured roads. Ghat roads will need work.
- **Few people.** Level A needs human eyes. More helpers mean more places at level A and B.

## What stands already

Test track, vehicles, people, the middle of Mangaluru with traffic, day and night, menus and a map editor. First models are done and go on getting better; so do lean, brakes, gears and sound of each vehicle, and settings for weak PCs.

## Look

- Cartoon, like Motor Town or The Simpsons: round, chunky shapes, a little too big wheels and heads, flat bright colours, few small details.
- A fictional region on the real street plan. People wear everyday modern clothes: T-shirts, shirts, jeans, shorts, dresses, hoodies, work clothes. No ethnic costume, no stereotypes.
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
