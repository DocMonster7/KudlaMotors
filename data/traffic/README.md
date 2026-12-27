# The traffic

`rules.json` holds every number the traffic follows. Each part says **how** it is known: `counted` (somebody stood there), `paper` (a study elsewhere), `estimated` (worked out from a source), `assumed` (nobody measured it: change it if you know better).

After a change: `uv run tools/traffic.py`. It takes about 45 seconds and writes `data/city/flow.json` for the game and `report.json` here.

1. **Trips.** People drive between houses and the places where streets leave the map, more often to near places than to far ones.
2. **Counts.** The trips are changed as little as possible until they fit the counts of 2018: 7 roads and 19 turnings at PVS, Bunts Hostel and Jyoti. A road never gets more than it can carry.
3. **Calendar.** Hour, weekday, holiday, school, month, day of the month and rain say how full each of the 8,760 hours of 2025 is.
4. **Flow.** Every road section holds, sends and receives vehicles in steps of 5 seconds (cell transmission model). The same steps run in the game, tied to its clock. Near the player they become vehicles one can see.

**How good is it?** See `report.json`. `fit` compares the model with the counts it knows. `left_out` is the honest test: a place is left out of the fit, and the model has to guess it. Turnings are hard to guess, roads easier.

**What nobody knows:** speeds, real counts on Sundays and on the days after pay day, how the rain changes traffic in an Indian city, counts after 2018, the seconds of the traffic lights. A count of one hour at any road would help: add it under `counts`, with its date and the place.

## Buses and people on foot

`buses.json` holds what is known about them, again with **how** for each part. After a change: `uv run tools/buses.py` (after `tools/traffic.py`). It writes `data/city/buses.json` for the game and `buses-report.json` here.

1. **Lines.** City, express and state buses drive along 14 lines. Which street a line takes is estimated; how many buses drive there is counted (2018). Their destinations have invented names.
2. **Passengers.** Pupils and students, hospital workers, visitors and everybody else, hour by hour. Only a small part of this is counted. Most of it is assumed, so take the totals as an order of size, not as a fact.
3. **People on foot.** Counted at noon at PVS, Bunts Hostel and Jyoti, spread over the other streets by the floor area of the houses beside them.
4. **In the game** a bus follows its line, stops in its box, and people get on and off.

## The people who live here

`people.json` holds what is known about them, again with **how** for each part. After a change: `uv run tools/inhabitants.py` (after `tools/buses.py`, about 20 seconds). It writes `data/city/people.json` and `people.bin`. **Every single person is made up; no data about real people is used.**

1. **How many.** 100,000, estimated from the wards of the Census 2011. Where the wards begin was not checked, so it can be wrong by a third.
2. **Homes, work, school.** Households live in the houses, by floor area. Work is where the big streets, shops, hospitals, schools and offices are. This split is assumed.
3. **The way to work.** How many go how far, and with what: Census 2011, table B-28, urban Dakshina Kannada. What lies too far away is behind one of the 17 places where streets leave the map. Since 2011 more people have vehicles; how many more is assumed.
4. **The day.** When somebody leaves, shops, visits friends or stays at home in the rain is assumed. It follows from the person and the date, so the same day is always the same.
5. **A life.** The first day everybody has an age that fits what they do. From then on somebody of each age dies as often as in the life table 2016-20 for the towns of Karnataka (babies: 14 of 1,000, 2023), and grown-ups have children as often as in the family survey 2019-21. A new pupil, student or worker goes where somebody goes who lives nearby, the same way. First year in the game: 12.8 births and 7.0 deaths for 1,000 people; Karnataka 2023, towns and villages: 15.2 and 6.8. Check: `tests/check_lives.gd`, 40 years.
6. **Moving.** The census of 2011 has a table only for the town of Mangaluru: 24,297 of 623,841 people had come less than a year ago, and why. How many leave again is **estimated** from how many are still there after 1 to 4 and 5 to 9 years: 13 of 100 in each year. For those who have lived here longer it is assumed. Newcomers find a home where others live too.
7. **Going out.** 3.7 meals a month in a restaurant is a number from large cities of India; for Mangaluru there is none. How that is spread over the week, and all about clubs, cinema and days out, is **assumed**. Check: `tests/check_evening.gd`, a whole week.
8. **Autos.** Half of the autos that none of the inhabitants has taken carry made-up passengers (`fares` in `rules.json`): one, two or three. The half is Errol's choice, not a count; how often one, two or three is **assumed**. Taxis the same. In a car that belongs to none of the inhabitants the driver is alone in 50 of 100, with one more in 25, two in 15 and three in 10: 1.85 people in a car. This is **assumed** too, and agreed with Errol. The only count we found is from the roads out of Puducherry, 3.0 people in a car ([mobility plan](https://transport.py.gov.in/sites/default/files/CMP%20Ex%20Sum.pdf)); those are long trips, so we take less in the city. A police car and an ambulance have two people, a mini lorry, van and lorry only the driver.
9. **People in the buses.** `tools/buses.py` works out how many people are in a bus of every line, between every two stops, in every hour (`aboard` in `data/city/buses.json`). A bus begins with this number, up to 30 % more or less (**assumed**). At a stop as many get off and on as the tool says for this stop. The numbers are as good as those of the passengers (point 2): the average load is **assumed**, only part of the rest is counted. Seats: 35, 45 and 43; whoever finds none stands.
9. **In the game** only those on their way near the player are drawn. How much drives and walks there is still what was counted; inhabitants take the place of some of the strangers.

**Does not fit yet:** in the census 49 % of those who travel to work take the bus, here 23 %, because only 14 lines are in the game. Whoever finds no line walks or takes an auto.

## The law the traffic follows

| Rule | From | In the game |
| --- | --- | --- |
| Keep left | Driving Regulations 2017 | everybody |
| Red: stop. A left turn on red is allowed after giving way | 12 | at the four junctions with working lights |
| The bigger road first; roads alike: whoever comes from the right | 9, 15 | junctions without lights |
| Whoever is in the roundabout first | 10 | roundabouts |
| Do not enter a junction that is blocked | 9 | everybody |
| Stop for people on a crossing | 39 | zebra crossings |
| No overtaking at a junction | 14 | the centre line is drawn through there |
| Centre line, lane lines, stop line, give way line, bus box | IRC:35-2015 | drawn on the road |
| Green in turn, a round of 120 s at most | IRC:93-1985 | `scripts/signals.gd` |

Police barricades stand only where Mangalore OSS recorded one.

| Source | What for |
| --- | --- |
| Mangaluru Smart City Limited, project report Smart Road Package 4, 2018 | counts, hours of the day, kinds of vehicles |
| Kanagaraj and Treiber 2018, arXiv 1805.05076 | how close people drive behind each other, measured in Chennai |
| Chakraborty and Chakroborty 2017 | months, 21 counting places on Indian highways |
| Government of Karnataka, DPAR 16 HHL 2024 | holidays of 2025 |
| News Karnataka and Daijiworld, September 2025 | which traffic lights work |
| [Open-Meteo](https://open-meteo.com), ERA5, Copernicus Climate Change Service (CC BY 4.0) | rain of every hour of 2025, `rain-2025.json` |
| arXiv 2105.13907 | the way to simulate a whole city in seconds |
| IRC:35-2015, IRC:93-1985, IRC:103-2012 | road marks, traffic lights, people on foot |
| Motor Vehicles (Driving) Regulations 2017 | who goes first |
| Indian Journal of Community Health 2017 | how pupils of Mangaluru get to school |
| OpenStreetMap contributors (ODbL) | bus stops, colleges, hospitals |
