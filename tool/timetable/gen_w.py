import os
import json, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wmap import M as _M
import unicodedata
def nz(t):
    t = unicodedata.normalize('NFD', t).replace('\u200c','').replace('\u200d','')
    return ' '.join(t.split())
M = {nz(k): v for k, v in _M.items()}
repo = sys.argv[1]
raw = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'w_raw.json'))
seed = {r['train_number']: r for r in json.load(open(f'{repo}/assets/timetable/timetable_seed.json'))}
keys = set(json.load(open(f'{repo}/assets/rail/segments.json'))['stations'])
ALIAS = {'jamalpur':'jamalpur_town', "cox's bazar":'cox_s_bazar', 'dhaka cantt':'dhaka_cantonment'}
def key_of(n):
    n2 = n.lower(); k = ALIAS.get(n2, n2.replace(' ', '_')); return k if k in keys else None
def hm(t):
    if not t or not t.isdigit(): return None
    h, m_ = int(t[:2]), int(t[2:])
    return f'{h:02d}:{m_:02d}' if h < 24 and m_ < 60 else None
def mins(s): return int(s[:2])*60 + int(s[3:])
out = {}; problems = []
for num, stops in raw.items():
    tr = seed[num]; ok_ = key_of(tr['origin_station']); dk = key_of(tr['destination_station'])
    seq = []
    for s in stops:
        k = M.get(nz(s['name']))
        if k is None:
            if s['name'].strip(): problems.append(f'{num}: unmapped {s["name"]}')
            continue
        assert k in keys, k
        seq.append({'station': k, 'arr': hm(s['arr']), 'dep': hm(s['dep'])})
    # endpoints
    if seq and seq[0]['station'] != ok_: seq.insert(0, {'station': ok_, 'arr': None, 'dep': tr['departure_time']})
    if seq and seq[-1]['station'] != dk: seq.append({'station': dk, 'arr': tr['arrival_time'], 'dep': None})
    seq[0] = {'station': ok_, 'arr': None, 'dep': tr['departure_time']}
    seq[-1] = {'station': dk, 'arr': tr['arrival_time'], 'dep': None}
    for s in seq[1:-1]:
        if s['arr'] is None: s['arr'] = s['dep']
        if s['dep'] is None: s['dep'] = s['arr']
        dwell = (mins(s['dep']) - mins(s['arr'])) % 1440
        if dwell > 90:  # OCR/print slip (e.g. 06:19/09:21): keep arrival
            problems.append(f"{num}: implausible dwell at {s['station']} {s['arr']}-{s['dep']}, using arrival")
            s['dep'] = s['arr']
    # monotonic check (with day wrap); fix single bad dep by clamping to arr
    def flat(seq):
        t = []; 
        for s in seq:
            for f in ('arr','dep'):
                if s[f]: t.append((s, f, mins(s[f])))
        return t
    prev = None; day = 0
    for s, f, m in flat(seq):
        v = m + day
        if prev is not None and v < prev:
            if prev - v > 12*60: day += 1440; v += 1440
            else:
                problems.append(f'{num}: time goes back at {s["station"]} {f} {s[f]}')
                if f == 'dep' and s['arr']: s['dep'] = s['arr']; v = mins(s['arr']) + day
        prev = v
    if len({s['station'] for s in seq}) != len(seq): problems.append(f'{num}: duplicate station')
    out[num] = seq
json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'stops_western.json', 'w'), ensure_ascii=False, indent=0)
print(len(out), 'trains'); print('\n'.join(problems))
