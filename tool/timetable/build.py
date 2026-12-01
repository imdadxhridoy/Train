import json, re, sys
import os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lists import *
repo = sys.argv[1]
seg = json.load(open(f'{repo}/assets/rail/segments.json'))
keys = set()
def walk(o):
    if isinstance(o, dict):
        for k in ('station_key','key','from','to','a','b','from_key','to_key'):
            v = o.get(k)
            if isinstance(v, str): keys.add(v)
        for v in o.values(): walk(v)
    elif isinstance(o, list):
        for v in o: walk(v)
keys=set(seg['stations'])
if isinstance(seg, dict) and 'stations' in seg and isinstance(seg['stations'], dict): keys |= set(seg['stations'])
ALIAS = {'dhaka cantt':'dhaka_cantonment','ishurdi':'ishwardi','jamalpur':'jamalpur_town',"cox's bazar":'cox_s_bazar'}
def norm(s):
    s = re.sub(r'[_\-.,]', ' ', s).lower(); return re.sub(r'\s+',' ',s).strip()
def resolve(n):
    a = ALIAS.get(norm(n))
    if a and a in keys: return a
    k = norm(n).replace(' ','_'); return k if k in keys else None
URLS={'eastern':'https://railway.gov.bd/pages/static-pages/691997bf933eb65569ddec51','western':'https://railway.gov.bd/pages/static-pages/691997b8933eb65569dde71d'}
rows=[]; hm=re.compile(r'^([01]\d|2[0-3]):[0-5]\d$'); unresolved=set(); seen=set()
groups=[(EASTERN_INTERCITY,'intercity','eastern'),(EASTERN_MAIL,None,'eastern'),(WESTERN_INTERCITY,'intercity','western'),(INTERNATIONAL,'international','western'),(WESTERN_MAIL,None,'western')]
for lst, st, zone in groups:
    for (no,en,bn,off,o,d,de,a) in lst:
        assert hm.match(d) and hm.match(a), no
        assert no not in seen, no; seen.add(no)
        for s in (o,de):
            assert s in ST_BN, s
            if resolve(s) is None: unresolved.add(s)
        stype = st or ('commuter' if ('Commuter' in en or 'Shuttle' in en) else 'mail_express')
        note = f'{zone.capitalize()} zone, Working Time Table No. 54 (effective 10 March 2025).'
        if st=='international': note += ' Runs on specific days of the week only; check the current schedule before travel.'
        if no in ('807','808'): note += ' Train name was not printed in the timetable.'
        rows.append(dict(train_number=no, train_name_en=en, train_name_bn=bn, service_type=stype,
          weekly_off_day=off if off else (None if st=='international' else 'No'), origin_station=o, origin_station_bn=ST_BN[o], departure_time=d,
          destination_station=de, destination_station_bn=ST_BN[de], arrival_time=a, intermediate_stops=None,
          schedule_effective_date='2025-03-10 (Timetable No. 54)', source_url=URLS[zone],
          source_document=f'Bangladesh Railway Working Time Table No. 54, {zone} zone (official PDF)',
          verification_status='official_pdf_transcription', confidence='high' if zone=='western' else 'medium',
          notes=note))
import os
_here = os.path.dirname(os.path.abspath(__file__))
STOPS = {}
for f in ('stops_western.json', 'stops_eastern.json'):
    fp = os.path.join(_here, f)
    if os.path.exists(fp): STOPS.update(json.load(open(fp)))
for r in rows:
    st = STOPS.get(r['train_number'])
    r['stops'] = st if st else None
    r.pop('intermediate_stops', None)
rows.sort(key=lambda r:(int(r['train_number'])))
json.dump(rows, open(f'{repo}/assets/timetable/timetable_seed.json','w'), ensure_ascii=False, indent=2)
print(len(rows), 'rows; unresolved:', sorted(unresolved)); print(len(keys),'keys')
