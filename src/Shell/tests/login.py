#!/usr/bin/env python3
"""The login service, as far as the bus can tell: Ada and Bob, whose password is
"secret". It says each thing that it is asked.
usage: login.py"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../Settings/tests'))
from bus import answer, call, hear, send

call('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'RequestName', 'su', 'io.jinx.Login', 4)
answer()
print('serves', flush=True)
while True:
    kind, head, args = hear()
    if kind != 1: continue
    reply = [(5, ('u', head['serial'])), (6, ('s', head[7]))]
    asked = head[3]
    print('asked', asked, *args, flush=True)
    if asked == 'People':
        send(2, reply, 'a(ssxb)', [[('ada', 'Ada Lovelace', 1000, 0), ('bob', 'Bob', 1001, 1)]])
    elif asked in ('LogIn', 'Unlock'):
        send(2, reply, 'b', [int(args[-1] == 'secret')])
    else:
        send(2, reply, '', [])
