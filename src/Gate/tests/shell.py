# What stands for the shell on the bus: it gives the one picture to whoever asks, and
# says by which name that was.
import os, sys
sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)) + '/../../Settings/tests')
from bus import answer, bus, call, hear, send

call('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'RequestName', 'su', 'io.jinx.Capture', 0)
answer()
print('ready', flush=True)
bus.settimeout(None)
while True:
    kind, fields, said = hear()
    if kind == 1 and fields.get(3) == 'Take':
        print('asked for', said[1], flush=True)
        send(2, [(5, ('u', fields['serial'])), (6, ('s', fields[7]))], 's', [sys.argv[1]])
