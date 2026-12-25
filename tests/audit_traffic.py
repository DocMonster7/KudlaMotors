"""What tests/audit_traffic.gd wrote down, against data/traffic/rules.json: python3 tests/audit_traffic.py"""
import json, glob, statistics as st, sys, os
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')); S = [q for f in sorted(glob.glob('build/traffic/*.json')) if not f.endswith('report.json') for q in json.load(open(f))]; F = json.load(open('data/city/flow.json')); bad = 0
def ok(what, say):
    global bad; bad += not what; print('  ', 'ok  ' if what else 'FAIL', say)
print(len(S), 'places and hours'); big = [q for q in S if q['goal'] >= 8]; assert S
off = [abs(q['seen'] - q['goal']) / q['goal'] for q in big]; ok(st.median(off) < .15, f'vehicles against the model: median {st.median(off):.0%} off, {sum(o < .25 for o in off)} of {len(off)} places within 25 %')
full = [q for q in S if q['real'] > q['goal'] + 1]; print('        the computer limit cuts', len(full), 'of', len(S), 'places; there', round(100 * st.mean(q['goal'] / q['real'] for q in full)) if full else '-', '% are shown; most wanted', round(max(q['real'] for q in S)))
went, should = sum(q['went'] for q in big), sum(q['should'] * q['goal'] / max(q['real'], 1) for q in big); ok(.4 < went / should < 1.3, f'metres driven against the model (which knows no red lights and no waiting at corners): {went / should:.0%}')
print('        average speed in the game', round(3.6 * went / sum(q['seen'] for q in big), 1), 'km/h, standing', f"{st.mean(q['standing'] for q in big):.0%}")
K = {}; W = {}
for q in S:
    n = sum(q['kinds'].values())
    for k, v in q['kinds'].items(): K[k] = K.get(k, 0) + v
n = sum(K.values()); names = {'two': 'two-wheelers', 'three': 'auto-rickshaws', 'car': 'cars', 'bus': 'buses', 'truck': 'trucks'}; two = F['kinds']
for k in ('two', 'three', 'car', 'bus', 'truck'):
    a, b = sorted((two['main'][k], two['other'][k])); x = 100 * K.get(k, 0) / n; ok(a - 4 <= x <= b + 4, f'{names[k]}: {x:.1f} % in the game, counted {a} to {b} %')
off = [q for q in S if q['off_road']]; ok(len(off) <= len(S) * .02, f'{len(off)} places where a vehicle left the street' + ''.join(f"\n          {q['at']} {q['street']} {q['who']} {q['over']:.1f} m over the edge" for q in off[:6]))
jam = [q for q in S if q['stuck'] > 25]; ok(len(jam) <= len(S) * .03, f'{len(jam)} places where somebody stood longer than 25 s' + ''.join(f"\n          {q['at'][0]:.0f},{-q['at'][1]:.0f} {q['street']} {q['stuck']:.0f} s, {q['date']} {q['hour']}:00" for q in jam[:8]))
walk = [q for q in S if q['people_goal'] >= 4]; off = [abs(q['people'] - q['people_goal']) / q['people_goal'] for q in walk]; ok(st.median(off) < .2, f'people against the model: median {st.median(off):.0%} off at {len(walk)} places; most wanted {max(q["people_real"] for q in S):.0f}, most shown {max(q["people"] for q in S):.0f}')
for key, say in (('in_road', 'people walk or stand in the road'), ('in_house', 'people are in a house')): off = [q for q in S if q[key]]; ok(len(off) <= len(S) * .03, f'{len(off)} places where {say}' + ''.join('\n          ' + q['where'] for q in off[:8]))
a, b = sum(q['buses'] for q in S), sum(q['buses_should'] for q in S); ok(.6 < a / max(b, .1) < 1.6, f'buses: {a:.0f} seen, {b:.0f} belong there; without a line: {sum(q["off_line"] for q in S)}')
for name, hs in (('night 1-4', range(1, 5)), ('morning 8-11', range(8, 12)), ('evening 17-19', range(17, 20))): v = [q['real'] for q in S if q['hour'] in hs]; print('        on average', round(st.mean(v), 1) if v else '-', 'vehicles near the player,', round(st.mean([q['people_real'] for q in S if q['hour'] in hs]), 1) if v else '-', 'people,', name)
json.dump(S, open('build/traffic/report.json', 'w')); print('failed', bad); sys.exit(bad > 0)
