# Credits

## Map data: Mangalore OSS

The map of Mangaluru for this game comes from **[Mangaluru in 3D by Mangalore OSS](https://github.com/Mangalore-OSS/Mangalore-OSS.github.io)**, MIT licence, Copyright (c) 2026 Mangalore OSS contributors. Kudla Motors is a separate project; Mangalore OSS does not run it.

**In the game:** the main road from State Bank to Lalbagh with its buildings, lamps, poles, walls, trees and crossings; the weight, power, gears and steering of the auto, small car, bus and mini lorry (`data/vehicles/`); and the way pull and drag are worked out (`scripts/vehicle.gd`).

The rest of the city comes from **© [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors**, Google Open Buildings, the terrain GEM-15 (made by Google, CC BY 4.0) and tree heights by Meta and the World Resources Institute. **`data/city/` is under the Open Database Licence, not MIT:** [who, what and how changed](data/city/README.md).

Rain of every hour of 2025: [Open-Meteo](https://open-meteo.com), from ERA5 of the Copernicus Climate Change Service, CC BY 4.0. Bus stops, colleges and hospitals: © OpenStreetMap contributors. All sources of the traffic: [data/traffic](data/traffic/README.md).

How the inhabitants travel to work: [Census of India 2011, table B-28](https://censusindia.gov.in/nada/index.php/catalog/13983), Office of the Registrar General & Census Commissioner, India. All inhabitants are made up.

Who moves to Mangaluru: [Census of India 2011, table D-03 UA](https://censusindia.gov.in/nada/index.php/catalog/10980). How often people eat out: National Restaurant Association of India, Food Services Report 2024. Where restaurants, bars and cinemas are: © OpenStreetMap contributors, ODbL.

How long they live and how many children are born: [SRS based abridged life tables 2016-20](https://www.lifetable.de/File/GetDocument/data%5CIND%5CIND020220162020AU1.pdf), Registrar General of India; [National Family Health Survey 2019-21, Karnataka](https://www.dhsprogram.com/pubs/pdf/FR374/FR374_Karnataka.pdf), IIPS and ICF; Economic Survey 2025-26, table 8.2, Government of India.

- **Open question.** Mangalore OSS says that many sizes were read from Google Street View and that it has not confirmed that Google's terms allow this. See its [THIRD-PARTY.md](https://github.com/Mangalore-OSS/Mangalore-OSS.github.io/blob/main/THIRD-PARTY.md).
- Names and signs of real shops, schools and companies stay out of the game.

## Models

| What | Made by | Licence |
| --- | --- | --- |
| Trees, bushes, ferns, grass, flowers (`models/nature/`) | [Quaternius, Stylized Nature MegaKit](https://store.godotengine.org/asset/quaternius/stylized-nature-megakit/), free version | CC0 |
| Build mode (`scripts/builder.gd`, changed), its houses, streets and trees (`models/builder/`), sounds | [Kenney, Starter Kit City Builder](https://store.godotengine.org/asset/kenney/starter-kit-city-builder/) | MIT, Copyright (c) 2025 Kenney; models and sounds CC0 |
| Sky, sun, moon, clouds, stars (`addons/sky_3d/`; pictures made smaller) | [Cory Petkovsek and contributors, J. Cuéllar, Sky3D](https://github.com/TokisanGames/Sky3D) | MIT, texts in the folder; the Milky Way picture: ESO/S. Brunier, CC BY 4.0 |
| Colour of the picture (`addons/post_effect_stack/`: colour grading and basic adjust) | [Hot Spud Lab, Post Effect Stack](https://store.godotengine.org/asset/hotspudlab/post-effect-resource/) | MIT, Copyright (c) 2026 Hot Spud Lab |
| Wipe from the start screen (`addons/transition/`) | [Cashew OldDew, Universal Transition Shader](https://store.godotengine.org/asset/cashew-olddew/universal-transition-shader/) | CC0 |
| Horns and crashes (`sounds/honk_*`, `impact_*`) | Godot Engine contributors, Truck Town demo | MIT, Copyright (c) 2014-present Godot Engine contributors, (c) 2007-2014 Juan Linietsky, Ariel Manzur |
| Footsteps (`sounds/step-*`) | Jeh3no, Third Person Controller | MIT, Copyright (c) 2024 Jeh3no |
| Lettering of the game and the logo (`fonts/`) | Juan Montoreano, Lilita One | SIL Open Font Licence 1.1, text in `fonts/` |
| Lettering on some shop signs | Montserrat, Comfortaa, Open Sans | SIL Open Font Licence 1.1 |
| Engine and skid sounds (`sounds/`) | [Kenney, Starter Kit Racing](https://store.godotengine.org/asset/kenney/starter-kit-racing/) | CC0 (sounds) |
| People: bodies, clothes, hair, glasses (`models/people/`) | [Configura Team, Configura](https://store.godotengine.org/asset/configura-team/configura/), example model, changed | MIT, text in `models/people/LICENSE-Configura.txt` |
| Walking, running, standing, driving | [Quaternius, Universal Animation Library](https://store.godotengine.org/asset/quaternius/universal-animation-library/), free version, changed | CC0 |

The buses are our own (`tools/make_vehicles.py`), MIT. Everything else comes from the makers under "Models under CC BY 4.0" below.

## Engine

[Godot Engine](https://godotengine.org), MIT licence, with Jolt Physics.

## The MIT licence text

It is the same for Mangalore OSS, Kenney, Sky3D, Post Effect Stack, the Godot demos, Configura and Jeh3no; only the line with the copyright differs, see above.

    MIT License

    Copyright (c) 2026 Mangalore OSS contributors

    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.

## Models under CC BY 4.0

These models come from Sketchfab under [Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/). They stay under that licence, not under MIT: whoever passes them on names the makers too. **Changed for this game** (vehicles: `tools/import_vehicles.py`, wheels taken off, brought to size, paint made changeable, badges, names and number plates of the makers removed; the windows made see-through, with seats, dashboard and wheel of our own behind them, `tools/mark_glass.py` and `scripts/cabin.gd`; the others: `tools/take_apart.py`): cut into single models, brought to real size and direction, pictures made smaller, light made flat, wheels cut off so that they turn, number plates of the auto-rickshaw and a badge on the front of four cars left out.

| Used for | Title | Maker |
| --- | --- | --- |
| small hatchback | [Small Hatchback #1](https://sketchfab.com/3d-models/small-hatchback-1-ca238cea4bd649d096ceffc8ed2fbf0a) | [Han66st](https://sketchfab.com/Han66st) |
| old sedan, estate car | [Lowpoly Sedan & Wagon](https://sketchfab.com/3d-models/lowpoly-sedan-wagon-e11a46478c674b279fe9d299b2125c30) | [Han66st](https://sketchfab.com/Han66st) |
| family car | [Indonesian LMPV 2](https://sketchfab.com/3d-models/indonesian-lmpv-2-13dd216f01124fb89d9e3da21015c6bf) | [Han66st](https://sketchfab.com/Han66st) |
| large family car | [MPV 2](https://sketchfab.com/3d-models/mpv-2-eff0a2db0bcf46c59c5bfe1c8804083d) | [Han66st](https://sketchfab.com/Han66st) |
| scooter | [Vario PSX Style - Han66st](https://sketchfab.com/3d-models/vario-psx-style-han66st-6c67aa3f3c60455ba12780f442c65a81) | [Han66st](https://sketchfab.com/Han66st) |
| mini lorry, delivery van | [Han66st - Pickup Car (Free)](https://sketchfab.com/3d-models/han66st-pickup-car-free-c86ac6d05609482fb5f66eb49a44ae65) | [Han66st](https://sketchfab.com/Han66st) |
| police car | [Han66st - Indonesian Police Car (Free)](https://sketchfab.com/3d-models/han66st-indonesian-police-car-free-f548bd218ba94711b16cf1aeeee028ff) | [Han66st](https://sketchfab.com/Han66st) |
| compact SUV | [Urban '10 - Low poly model](https://sketchfab.com/3d-models/urban-10-low-poly-model-2866efdfa943484391ef8313768e074d) | [Daniel Zhabotinsky](https://sketchfab.com/DanielZhabotinsky) |
| sedan, taxi | [Kiri '10 - Low poly model](https://sketchfab.com/3d-models/kiri-10-low-poly-model-7fd6e15785fa4aa9bfd6e31eb7c97ba6) | [Daniel Zhabotinsky](https://sketchfab.com/DanielZhabotinsky) |
| box lorry | [LCT 3000 '95 - Low poly model](https://sketchfab.com/3d-models/lct-3000-95-low-poly-model-663a0953c038434a918cb85725c88ffa) | [Daniel Zhabotinsky](https://sketchfab.com/DanielZhabotinsky) |
| small van | [Small Van](https://sketchfab.com/3d-models/small-van-e2427c68f2f14b1aa4abe104cfad6496) | [Nirmal.Justin](https://sketchfab.com/Nirmal.Justin) |
| auto-rickshaw | [Low Poly Autorickshaw aka TukTuk](https://sketchfab.com/3d-models/low-poly-autorickshaw-aka-tuktuk-c7c87455ad014b3f9fc8c9fb2d164a61) | [Nirmal.Justin](https://sketchfab.com/Nirmal.Justin) |
| motorbike | [Simson S51 low-poly](https://sketchfab.com/3d-models/simson-s51-low-poly-e477933771784117987856150be2e973) | [mostar15](https://sketchfab.com/mostar15) |
| ambulance | [Japanese Ambulance Van](https://sketchfab.com/3d-models/japanese-ambulance-van-8785bdc40ea64f19907bcefe86aabb11) | [Pavel Gorbachev](https://sketchfab.com/paul_sawyer_11) |
| ready-made houses, bus stop, containers, drums, crates, cones, barriers | [Low Poly City / CartoCity Pack / Cartoonsih City](https://sketchfab.com/3d-models/low-poly-city-cartocity-pack-cartoonsih-city-d56ffa39bb7440afb1d09aa615a743d6) | [DevPoly3D](https://sketchfab.com/DevPoly3D) |
| coconut palms | [Low Poly Coconut Palm Pack (25 Variations)](https://sketchfab.com/3d-models/low-poly-coconut-palm-pack-25-variations-781554a857644515b335a5c713c3bc79) | [Jesiel Ternero](https://sketchfab.com/jesielt) |
| crows | [Low Poly Crow](https://sketchfab.com/3d-models/low-poly-crow-ae4159d55561493ab5481450c094847c) | [Tsar Games](https://sketchfab.com/borymaster3) |
| dog | [Low poly doggy](https://sketchfab.com/3d-models/low-poly-doggy-1c8c763518ab4751bfcddf0b6a34011a) | [Joe McDowall](https://sketchfab.com/joboto) |
| warning panel | [Traffic Cones](https://sketchfab.com/3d-models/traffic-cones-e03b1d2dfdc0416bb8324d15573ea60c) | [NotAnotherApocalypticCo.](https://sketchfab.com/notanotherapocalypticco) |
| street lamps | [Various Low-Poly Street Lights](https://sketchfab.com/3d-models/various-low-poly-street-lights-1173b0c4d9b0400bbeaafbee0e94ca59) | [KMB3D](https://sketchfab.com/kmb_jr) |
