#!/usr/bin/env python3
"""A program that plays something, as far as the bus can tell (MPRIS). It says each
thing that it is told to do, does it, and takes 'pause' or 'title <text>' on standard
input for what is done to it elsewhere. Without input it ends.
usage: player.py <name> <title> <picture>"""
import os, select, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../Settings/tests'))
import bus
from bus import answer, call, hear, send, signal

name, title, picture = sys.argv[1:]
status = 'Playing'
path, its, properties = '/org/mpris/MediaPlayer2', 'org.mpris.MediaPlayer2.Player', 'org.freedesktop.DBus.Properties'
def values():
    return [('PlaybackStatus', ('s', status)),
            ('Metadata', ('a{sv}', [('xesam:title', ('s', title)), ('xesam:artist', ('as', ['Ada'])), ('mpris:artUrl', ('s', 'file://' + picture))]))] \
        + [(k, ('b', 1)) for k in ('CanControl', 'CanPlay', 'CanPause', 'CanGoNext', 'CanGoPrevious')]
def changed():
    signal(path, properties, 'PropertiesChanged', 'sa{sv}as', its, values()[:2], [])

call('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'RequestName', 'su', 'org.mpris.MediaPlayer2.' + name, 4)
answer()
print('plays', flush=True)
while True:
    for ready in select.select([bus.bus, 0], [], [])[0]:
        if ready == 0:
            line = os.read(0, 1000).decode().strip()
            if not line: sys.exit()
            if line == 'pause': status = 'Paused'
            elif line.startswith('title '): title = line[6:]
            changed()
            continue
        kind, head, args = hear()
        if kind != 1: continue
        reply = [(5, ('u', head['serial'])), (6, ('s', head[7]))]
        if head[3] == 'GetAll':
            send(2, reply, 'a{sv}', [values() if args[0] == its else [('Identity', ('s', name))]])
            continue
        send(2, reply, '', [])
        print('told to', head[3], flush=True)
        if head[3] in ('Play', 'Pause'): status = {'Play': 'Playing', 'Pause': 'Paused'}[head[3]]
        if head[3] in ('Next', 'Previous'): title = head[3]
        changed()
