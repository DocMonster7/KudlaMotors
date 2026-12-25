# Credits

## Map data: Mangalore OSS

The map of Mangaluru for this game comes from **[Mangaluru in 3D by Mangalore OSS](https://github.com/Mangalore-OSS/Mangalore-OSS.github.io)**, MIT licence, Copyright (c) 2026 Mangalore OSS contributors. Kudla Motors is a separate project; Mangalore OSS does not run it.

**In the game:** the main road from State Bank to Lalbagh with its buildings, lamps, poles, walls, trees and crossings; the weight, power, gears and steering of the auto, small car, bus and mini lorry (`data/vehicles/`); and the way pull and drag are worked out (`scripts/vehicle.gd`).

The rest of the city comes from **© [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors**, Google Open Buildings, the terrain GEM-15 (made by Google, CC BY 4.0) and tree heights by Meta and the World Resources Institute. **`data/city/` is under the Open Database Licence, not MIT:** [who, what and how changed](data/city/README.md).

Rain of every hour of 2025: [Open-Meteo](https://open-meteo.com), from ERA5 of the Copernicus Climate Change Service, CC BY 4.0. Bus stops, colleges and hospitals: © OpenStreetMap contributors. All sources of the traffic: [data/traffic](data/traffic/README.md).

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

The small car, the city bus and the mini lorry are our own (`tools/make_vehicles.py`), MIT. Everything else comes from the makers under "Models under CC BY 4.0" below.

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

These models come from Sketchfab under [Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/). They stay under that licence, not under MIT: whoever passes them on names the makers too. **Changed for this game** (`tools/take_apart.py`): cut into single models, brought to real size and direction, pictures made smaller, light made flat, wheels cut off so that they turn, number plates of the auto-rickshaw and a badge on the front of four cars left out.

| Used for | Title | Maker |
| --- | --- | --- |
| hatchback, sedan, police car, ambulance | [4 Low Poly Toon City Cars](https://sketchfab.com/3d-models/4-low-poly-toon-city-cars-cdce7c9c2a17473cadd03ce4746b4f13) | [Viktor Tselikov](https://sketchfab.com/tselikov.viktor) |
| auto-rickshaw | [Chennai Auto](https://sketchfab.com/3d-models/chennai-auto-d9d910b23dc94b22be33c88dd957103c) | [Mithun_Rajan](https://sketchfab.com/Mithun_Rajan) |
| motorbike | [LowPoly-Bike](https://sketchfab.com/3d-models/lowpoly-bike-7f3eb6e79a124115a2b2b4cb2ae87bc1) | [hamzasaghir098](https://sketchfab.com/hamzasaghir098) |
| taxi, coupe, van, compact, wagon, minivan, saloon | [Low Poly Car Set](https://sketchfab.com/3d-models/low-poly-car-set-9b8a51478e404a3594e11584b90a0e91) | [BetelgeuseMan](https://sketchfab.com/betelgeuseman) |
| ready-made houses, bus stop, containers, drums, crates, cones, barriers | [Low Poly City / CartoCity Pack / Cartoonsih City](https://sketchfab.com/3d-models/low-poly-city-cartocity-pack-cartoonsih-city-d56ffa39bb7440afb1d09aa615a743d6) | [DevPoly3D](https://sketchfab.com/DevPoly3D) |
| coconut palms | [Low Poly Coconut Palm Pack (25 Variations)](https://sketchfab.com/3d-models/low-poly-coconut-palm-pack-25-variations-781554a857644515b335a5c713c3bc79) | [Jesiel Ternero](https://sketchfab.com/jesielt) |
| crows | [Low Poly Crow](https://sketchfab.com/3d-models/low-poly-crow-ae4159d55561493ab5481450c094847c) | [Tsar Games](https://sketchfab.com/borymaster3) |
| dog | [Low poly doggy](https://sketchfab.com/3d-models/low-poly-doggy-1c8c763518ab4751bfcddf0b6a34011a) | [Joe McDowall](https://sketchfab.com/joboto) |
| water tanker | [Tanker Truck (Bowser)](https://sketchfab.com/3d-models/tanker-truck-bowser-33fa260e257a42dc8cb20608761eef2d) | [BUKKBEEK](https://sketchfab.com/bukkbeek) |
| warning panel | [Traffic Cones](https://sketchfab.com/3d-models/traffic-cones-e03b1d2dfdc0416bb8324d15573ea60c) | [NotAnotherApocalypticCo.](https://sketchfab.com/notanotherapocalypticco) |
| street lamps | [Various Low-Poly Street Lights](https://sketchfab.com/3d-models/various-low-poly-street-lights-1173b0c4d9b0400bbeaafbee0e94ca59) | [KMB3D](https://sketchfab.com/kmb_jr) |
| scooter | [Vintage Pink Retro Scooter – Classic 3D Model](https://sketchfab.com/3d-models/vintage-pink-retro-scooter-classic-3d-model-faa545431ea14e9eaac98802e06271e6) | [mah.in](https://sketchfab.com/mah.in) |
