#!/usr/bin/env python3
"""A printer on the local network, and the service that prints, which keeps what it gets.
usage: printers.py <Nearby|Printing> <file to keep what is printed in>"""
import os, shutil, sys
what, kept = sys.argv[1:]
if what == 'Nearby': os.environ['DBUS_SESSION_BUS_ADDRESS'] = os.environ['DBUS_SYSTEM_BUS_ADDRESS']
sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), '../../Settings/tests'))
from bus import answer, bus, call, hear, send

call('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'RequestName', 'su', 'io.jinx.' + what, 0); answer()
print('ready', flush=True); bus.settimeout(None)
its = ['rp=ipp/print', 'ty=Inkling 3', 'note=Second floor', 'pdl=image/urf,application/pdf', 'Color=T', 'Duplex=T']
while True:
    kind, f, said = hear()
    if kind != 1: continue
    back = [(5, ('u', f['serial'])), (6, ('s', f[7]))]
    if f[3] == 'Services':
        # Nothing is new after the first, and that is waited for.
        if said[1]: continue
        one = ['Office', said[0], 'office.local', 631, ['192.168.1.9'], its, 0] if said[0] == '_ipps._tcp' else ['Office', said[0], 'office.local', 8631, ['127.0.0.1'], ['rs=eSCL', 'ty=Inkling 3'], 0]
        send(2, back, '(xa(sssxasasb))', [[1, [one] if said[0] in ('_ipps._tcp', '_uscan._tcp') else []]])
    elif f[3] == 'Details': send(2, back, '(a(sxxx)sbb)', [[[['na_letter_8.5x11in', 21590, 27940, 423], ['iso_a5_148x210mm', 14800, 21000, 423]], 'iso_a5_148x210mm', 1, 1]])
    elif f[3] == 'Print':
        with os.fdopen(said[0], 'rb') as file, open(kept, 'wb') as to: shutil.copyfileobj(file, to)
        print('printed', said[1], flush=True)
        send(2, back, 'x', [7])
    elif f[3] == 'Jobs': send(2, back, 'a(xsss)', [[]])
    else: send(2, back, '', [])
