#!/usr/bin/env python3
"""logind, as far as a light goes: has one below the folder be as it is told.
usage: lights.py <folder>"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../Settings/tests'))
from bus import answer, call, hear, send

call('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'RequestName', 'su', 'org.freedesktop.login1', 4)
answer()
print('there', flush=True)
while True:
    kind, head, args = hear()
    if kind != 1 or head[3] != 'SetBrightness': continue
    print('light', *args, flush=True)
    with open('%s/%s/%s/brightness' % (sys.argv[1], args[0], args[1]), 'w') as light: light.write('%d\n' % args[2])
    send(2, [(5, ('u', head['serial'])), (6, ('s', head[7]))], '', [])
