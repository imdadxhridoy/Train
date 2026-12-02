"""Tap the centre of the first UI node whose text/content-desc matches a regex.
Usage: tap_text.py <regex>   (uses adb; prints what it did)"""
import re, subprocess, sys, xml.etree.ElementTree as ET
pat = re.compile(sys.argv[1])
subprocess.run(['adb', 'shell', 'uiautomator', 'dump', '/sdcard/u.xml'], capture_output=True)
xml = subprocess.run(['adb', 'exec-out', 'cat', '/sdcard/u.xml'], capture_output=True, text=True).stdout
root = ET.fromstring(xml)
for n in root.iter('node'):
    t = (n.get('text') or '') + ' ' + (n.get('content-desc') or '')
    if pat.search(t):
        x1, y1, x2, y2 = map(int, re.findall(r'\d+', n.get('bounds')))
        subprocess.run(['adb', 'shell', 'input', 'tap', str((x1 + x2) // 2), str((y1 + y2) // 2)])
        print('tapped', repr(t.strip()[:40]), (x1 + x2) // 2, (y1 + y2) // 2)
        sys.exit(0)
print('no node matches', sys.argv[1])
