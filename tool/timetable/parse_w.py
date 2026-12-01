import os
import re, json, sys
BN = str.maketrans('০১২৩৪৫৬৭৮৯', '0123456789')
TIME = re.compile(r'\d{4}|-{2,}')
def toks(line):
    return [(m.start(), m.end(), m.group()) for m in TIME.finditer(line)]
def parse_page(path):
    L = [l.translate(BN).rstrip('\n') for l in open(path)]
    out = []
    for i, l in enumerate(L):
        inline = re.match(r'^\s*(\d{3,4})\s.*?এ ঃ', l)
        if inline and len(toks(l[inline.end():])) >= 1:
            num = inline.group(1)
            arr = [(x+inline.end(), y+inline.end(), t) for x, y, t in toks(l[inline.end():])]
            k = i + 1
            while k < len(L) and not L[k].strip(): k += 1
            dep = toks(L[k]); hdr = L[i-1]
            out.append(build(num, arr, dep, hdr)); continue
        if not re.match(r'^\s*এ ঃ', l): continue
        dep = toks(l[re.search('এ ঃ', l).end():]); off = re.search('এ ঃ', l).end()
        dep = [(a+off, b+off, t) for a, b, t in dep]
        j = i - 1
        num = None
        while j >= 0 and (L[j].strip() == '' or re.fullmatch(r'\s*\d{3,4}\s*', L[j])):
            if L[j].strip(): num = L[j].strip()
            j -= 1
        arr_line = L[j]
        m = re.match(r'^\s*(\d{3,4})\b', arr_line)
        if m: num = m.group(1)
        # strip leading number + train name: times start after first long gap following name
        arr = [(a, b, t) for a, b, t in toks(arr_line) if not (m and a < m.end())]
        hdr = L[j-1] if j-1 >= 0 else ''
        out.append(build(num, arr, dep, hdr))
    return out

def build(num, arr, dep, hdr):
    if True:
        cols = []
        # columns are defined by dep tokens and arr tokens; pair them by position
        pos = sorted(set([round((a+b)/2) for a, b, _ in arr] + [round((a+b)/2) for a, b, _ in dep]))
        # merge positions within 4 chars
        centers = []
        for p in pos:
            if centers and p - centers[-1][-1] <= 5: centers[-1].append(p)
            else: centers.append([p])
        centers = [sum(c)/len(c) for c in centers]
        def at(tokens, c):
            best = min(tokens, key=lambda t: abs((t[0]+t[1])/2 - c), default=None)
            return best[2] if best and abs((best[0]+best[1])/2 - c) <= 5 else None
        # names: split header into segments by 2+ spaces, assign by nearest center
        names = {k: [] for k in range(len(centers))}
        for mm in re.finditer(r'\S+(?: \S+)*', hdr):
            seg = mm.group()
            if re.fullmatch(r'\d{1,2}', seg) and mm.start() > 90: continue  # stop count
            # split overly long segments at single spaces if they span two columns
            parts = [(mm.start(), seg)]
            if len(centers) > 1:
                spans = [k for k, c in enumerate(centers) if mm.start()-3 <= c <= mm.end()+3]
                if len(spans) > 1:
                    # split at spaces nearest to column boundaries
                    words = [(w.start()+mm.start(), w.group()) for w in re.finditer(r'\S+', seg)]
                    parts = [(s, w) for s, w in words]
            for s, w in parts:
                c = s + len(w)/2
                k = min(range(len(centers)), key=lambda k: abs(centers[k]-c))
                names[k].append(w)
        row = []
        for k, c in enumerate(centers):
            row.append({'name': ' '.join(names[k]), 'arr': at(arr, c), 'dep': at(dep, c)})
        return {'num': num, 'stops': row}
res = {}
for p in sys.argv[1:]:
    for b in parse_page(p):
        res.setdefault(b['num'], []).extend(b['stops'])
json.dump(res, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'w_raw.json', 'w'), ensure_ascii=False, indent=1)
for k, v in res.items():
    print(k, len(v), ' | '.join(f"{s['name']}:{s['arr']}/{s['dep']}" for s in v))
