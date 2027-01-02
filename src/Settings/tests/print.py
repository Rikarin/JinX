#!/usr/bin/env python3
"""Prints by the portal as an application does, and says what it answers.
usage: print.py <title> <file> [<token>...]
Asks for the dialog first, unless a token is given, which is then used as it is; "-" is
none. With more tokens it prints that often."""
import os, sys
from bus import answer, call, hear

place, portal, name = '/org/freedesktop/portal/desktop', 'org.freedesktop.portal.Desktop', 'org.freedesktop.portal.Print'
title, path, tokens = sys.argv[1], sys.argv[2], sys.argv[3:]
def ask(member, signature, *args, files=()):
    call(portal, place, name, member, signature, *args, files=files)
    kind, f, said = answer()
    if kind != 2: print('refused', f.get(4)); sys.exit(1)
    while True:
        kind, f, body = hear()
        if kind == 4 and f.get(3) == 'Response' and f.get(1) == said[0]: return body[0], dict(body[1])

if not tokens:
    became, given = ask('PreparePrint', 'ssa{sv}a{sv}a{sv}', '', title, [], [], [])
    setup = dict(given.get('page-setup', []))
    print('prepared', became, *[setup.get(k) for k in ('Width', 'Height', 'MarginLeft', 'Orientation')] if setup else '', flush=True)
    if became: sys.exit()
    tokens = [given['token']]
for token in tokens:
    options = [] if token == '-' else [('token', ('u', int(token)))]
    with open(path, 'rb') if path != 'pipe' else os.fdopen(os.pipe()[0], 'rb') as file:
        print('printed', ask('Print', 'ssha{sv}', '', title, 0, options, files=[file.fileno()])[0], 'by', token, flush=True)
