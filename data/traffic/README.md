# The traffic

`rules.json` holds every number the traffic follows. Each part says **how** it is known: `counted` (somebody stood there), `paper` (a study elsewhere), `estimated` (worked out from a source), `assumed` (nobody measured it: change it if you know better).

After a change: `uv run tools/traffic.py`. It takes about 45 seconds and writes `data/city/flow.json` for the game and `report.json` here.

1. **Trips.** People drive between houses and the places where streets leave the map, more often to near places than to far ones.
2. **Counts.** The trips are changed as little as possible until they fit the counts of 2018: 7 roads and 19 turnings at PVS, Bunts Hostel and Jyoti. A road never gets more than it can carry.
3. **Calendar.** Hour, weekday, holiday, school, month, day of the month and rain say how full each of the 8,760 hours of 2025 is.
4. **Flow.** Every road section holds, sends and receives vehicles in steps of 5 seconds (cell transmission model). The same steps run in the game, tied to its clock. Near the player they become vehicles one can see.

**How good is it?** See `report.json`. `fit` compares the model with the counts it knows. `left_out` is the honest test: a place is left out of the fit, and the model has to guess it. Turnings are hard to guess, roads easier.

**What nobody knows:** speeds, real counts on Sundays and on the days after pay day, how the rain changes traffic in an Indian city, counts after 2018, the seconds of the traffic lights. A count of one hour at any road would help: add it under `counts`, with its date and the place.

| Source | What for |
| --- | --- |
| Mangaluru Smart City Limited, project report Smart Road Package 4, 2018 | counts, hours of the day, kinds of vehicles |
| Kanagaraj and Treiber 2018, arXiv 1805.05076 | how close people drive behind each other, measured in Chennai |
| Chakraborty and Chakroborty 2017 | months, 21 counting places on Indian highways |
| Government of Karnataka, DPAR 16 HHL 2024 | holidays of 2025 |
| News Karnataka and Daijiworld, September 2025 | which traffic lights work |
| [Open-Meteo](https://open-meteo.com), ERA5, Copernicus Climate Change Service (CC BY 4.0) | rain of every hour of 2025, `rain-2025.json` |
| arXiv 2105.13907 | the way to simulate a whole city in seconds |
