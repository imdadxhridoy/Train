"""Write firebase.json (dart-defines) from the FIREBASE_JSON secret.

Accepts either our firebase.json format or a Firebase google-services.json.
Prints only key names and checks, never values. Exit 1 if incomplete.
Usage: python3 tool/ci/firebase_config.py <out.json>  (secret in $FIREBASE_JSON)
"""
import json, os, re, sys

PACKAGE = 'com.radonshadow.railradar'
raw = os.environ.get('FIREBASE_JSON', '').strip()
if not raw:
    print('FIREBASE_JSON not set'); sys.exit(1)
try:
    d = json.loads(raw)
except Exception as e:
    print('FIREBASE_JSON is not valid JSON:', type(e).__name__); sys.exit(1)

if 'project_info' in d or 'client' in d:
    print('Input: google-services.json')
    pi = d.get('project_info', {})
    clients = d.get('client', [])
    pkgs = [c.get('client_info', {}).get('android_client_info', {}).get('package_name') for c in clients]
    print('Android apps in file:', pkgs)
    c = next((c for c, p in zip(clients, pkgs) if p == PACKAGE), None)
    if c is None:
        print(f'::warning::No app with package {PACKAGE}; using the first one. '
              'Add an Android app with that package in Firebase.')
        c = clients[0] if clients else {}
    keys = c.get('api_key') or [{}]
    out = {
        'FIREBASE_API_KEY': keys[0].get('current_key', ''),
        'FIREBASE_APP_ID': c.get('client_info', {}).get('mobilesdk_app_id', ''),
        'FIREBASE_PROJECT_ID': pi.get('project_id', ''),
        'FIREBASE_SENDER_ID': str(pi.get('project_number', '')),
        'FIREBASE_DATABASE_URL': pi.get('firebase_url', '') or os.environ.get('FIREBASE_DATABASE_URL', ''),
    }
else:
    print('Input: firebase.json format')
    out = {k: str(d.get(k, '')) for k in (
        'FIREBASE_API_KEY', 'FIREBASE_APP_ID', 'FIREBASE_PROJECT_ID',
        'FIREBASE_SENDER_ID', 'FIREBASE_DATABASE_URL')}

checks = {
    'FIREBASE_API_KEY': lambda v: v.startswith('AIza'),
    'FIREBASE_APP_ID': lambda v: bool(re.match(r'^1:\d+:android:[0-9a-f]+$', v)),
    'FIREBASE_PROJECT_ID': lambda v: bool(re.match(r'^[a-z0-9-]+$', v)),
    'FIREBASE_SENDER_ID': lambda v: v.isdigit(),
    'FIREBASE_DATABASE_URL': lambda v: v.startswith('https://') and
        ('firebaseio.com' in v or 'firebasedatabase.app' in v),
}
ok = True
for k, f in checks.items():
    good = bool(out[k]) and f(out[k])
    print(f'{k}: {"ok" if good else "MISSING/INVALID"}')
    ok &= good
if not ok:
    print('::error::Firebase config incomplete. If only FIREBASE_DATABASE_URL is missing, '
          'create the Realtime Database first, then download google-services.json again.')
    sys.exit(1)
json.dump(out, open(sys.argv[1], 'w'))
print('firebase.json written')
