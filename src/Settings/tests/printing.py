#!/usr/bin/env python3
"""The service that prints, which says what it is asked and prints nothing.
usage: printing.py"""
import os
from bus import answer, bus, call, hear, send

call('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'RequestName', 'su', 'io.jinx.Printing', 0); answer()
print('ready', flush=True); bus.settimeout(None)
while True:
    kind, f, said = hear()
    if kind != 1: continue
    text = os.pread(said[0], 100, 0).decode()
    print(f[3], repr(text), said[1], flush=True)
    os.close(said[0])
    if text == 'refused': send(3, [(4, ('s', 'org.freedesktop.DBus.Error.Failed')), (5, ('u', f['serial'])), (6, ('s', f[7]))], 's', ['no'])
    elif f[3] == 'Print': send(2, [(5, ('u', f['serial'])), (6, ('s', f[7]))], 'x', [7])
    else: send(2, [(5, ('u', f['serial'])), (6, ('s', f[7]))], '', [])
