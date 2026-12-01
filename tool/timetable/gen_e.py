import json, sys, os, math
here = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, here)
from east import E
repo = sys.argv[1]
seed = {r['train_number']: r for r in json.load(open(f'{repo}/assets/timetable/timetable_seed.json'))}
st = json.load(open(f'{repo}/assets/rail/segments.json'))['stations']
hm = lambda t: None if t == '-' else f'{t[:2]}:{t[2:]}'
mins = lambda s: int(s[:2])*60 + int(s[3:])
out = {}; bad = []
for num, stops in E.items():
    tr = seed[num]
    seq = []
    for k, a, d in stops:
        if k not in st: bad.append(f'{num}: unknown key {k}'); continue
        seq.append({'station': k, 'arr': hm(a), 'dep': hm(d)})
    if seq[0]['dep'] != tr['departure_time']: bad.append(f"{num}: dep {seq[0]['dep']} vs list {tr['departure_time']}")
    if seq[-1]['arr'] != tr['arrival_time']: bad.append(f"{num}: arr {seq[-1]['arr']} vs list {tr['arrival_time']}")
    seq[0]['dep'] = tr['departure_time']; seq[-1]['arr'] = tr['arrival_time']
    prev = None; day = 0
    for s in seq:
        for f in ('arr', 'dep'):
            if not s[f]: continue
            v = mins(s[f]) + day
            if prev is not None and v < prev:
                if prev - v > 720: day += 1440; v += 1440
                else: bad.append(f'{num}: backwards at {s["station"]} {f} {s[f]}')
            prev = v
    for a, b in zip(seq, seq[1:]):
        (la1, lo1), (la2, lo2) = st[a['station']][:2], st[b['station']][:2]
        p = math.pi/180
        km = 12742*math.asin(math.sqrt(math.sin((la2-la1)*p/2)**2 + math.cos(la1*p)*math.cos(la2*p)*math.sin((lo2-lo1)*p/2)**2))
        t = (mins(b['arr']) - mins(a['dep'])) % 1440
        if t == 0 or km/(t/60) > 100: bad.append(f"{num}: fast leg {a['station']}->{b['station']} {km:.0f}km {t}min")
        if t > 0 and km/(t/60) < 5 and t > 20: bad.append(f"{num}: slow leg {a['station']}->{b['station']} {km:.0f}km {t}min")
    out[num] = seq
json.dump(out, open(os.path.join(here, 'stops_eastern.json'), 'w'), ensure_ascii=False, indent=0)
print(len(out), 'trains', sum(len(v) for v in out.values()), 'stops'); print('\n'.join(bad))
