#!/usr/bin/env python3
"""Asks the portal for a file, or for a picture of the screen, and says what it answers, on a connection that
stays until then: a line for each thing that happens.
usage: ask.py <OpenFile|SaveFile|Screenshot> <title> [<option>=<value> ...] [--close | --close-of <object>]"""
import sys
from bus import answer, call, hear

place, portal = '/org/freedesktop/portal/desktop', 'org.freedesktop.portal.Desktop'
options, closes, other = [], False, None
given = sys.argv[3:]
while given:
    one = given.pop(0)
    if one == '--close': closes = True; continue
    if one == '--close-of': other = given.pop(0); continue
    name, value = one.split('=', 1)
    if name in ('multiple', 'directory', 'interactive'): options.append((name, ('b', int(value))))
    elif name in ('current_folder', 'current_file'): options.append((name, ('ay', value.encode() + b'\0')))
    elif name == 'filters': options.append((name, ('a(sa(us))', [(f.split(':')[0], [(int('/' in p), p) for p in f.split(':')[1].split(',')]) for f in value.split(';')])))
    else: options.append((name, ('s', value)))
if other:
    call(portal, other, 'org.freedesktop.portal.Request', 'Close')
    print('closed' if answer()[0] == 2 else 'refused', flush=True); sys.exit()
if sys.argv[1] == 'Screenshot': call(portal, place, 'org.freedesktop.portal.Screenshot', sys.argv[1], 'sa{sv}', '', options)
else: call(portal, place, 'org.freedesktop.portal.FileChooser', sys.argv[1], 'ssa{sv}', '', sys.argv[2], options)
kind, f, args = answer()
if kind != 2: print('refused', f.get(4)); sys.exit(1)
print('asked', args[0], flush=True)
if closes:
    call(portal, args[0], 'org.freedesktop.portal.Request', 'Close')
    print('closed' if answer()[0] == 2 else 'refused', flush=True); sys.exit()
while True:
    kind, f, body = hear()
    if kind == 4 and f.get(3) == 'Response' and f.get(1) == args[0]:
        print('answered', body[0], *[u for k, v in body[1] if k in ('uri', 'uris') for u in ([v] if k == 'uri' else v)], flush=True); break
