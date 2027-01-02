# What stands for jinx-nearby on the system's bus: a computer of that name, which another
# one has as well.
# usage: computer.py <name> <what it is found at>
import os, sys
sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)) + '/../../Settings/tests')
from bus import answer, bus, call, hear, send

call('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'RequestName', 'su', 'io.jinx.Nearby', 0)
answer()
bus.settimeout(None)
while True:
    kind, fields, said = hear()
    if kind == 1 and fields.get(3) == 'State':
        send(2, [(5, ('u', fields['serial'])), (6, ('s', fields[7]))], '(ssbb)', [(sys.argv[1], sys.argv[2], 1, 1)])
