#!/usr/bin/env python3
"""Asks the portal for a file and says what it answers, on a connection that
stays until then: a line for each thing that happens.
usage: ask.py <OpenFile|SaveFile> <title> [<option>=<value> ...] [--close | --close-of <object>]"""
import os, socket, struct, sys

class Out:
    def __init__(self): self.b = b''
    def pad(self, n): self.b += b'\0' * (-len(self.b) % n)
    def put(self, kind, v):
        if kind in 'so': self.pad(4); v = v.encode(); self.b += struct.pack('<I', len(v)) + v + b'\0'
        elif kind == 'g': self.b += bytes([len(v)]) + v.encode() + b'\0'
        elif kind in 'ub': self.pad(4); self.b += struct.pack('<I', v)
        elif kind == 'y': self.b += bytes([v])
        elif kind == 'v': self.put('g', v[0]); self.put(v[0], v[1])
        elif kind[0] == '(':
            self.pad(8)
            for k, x in zip(split(kind[1:-1]), v): self.put(k, x)
        elif kind[0] == 'a':
            inner = kind[1:]; self.pad(4); at = len(self.b); self.b += b'\0' * 4
            if inner[0] in '({': self.pad(8)
            start = len(self.b)
            for x in v:
                if inner[0] == '{': self.put('(' + inner[1:-1] + ')', x)
                else: self.put(inner, x)
            self.b = self.b[:at] + struct.pack('<I', len(self.b) - start) + self.b[at + 4:]

def split(sig):
    parts, i = [], 0
    while i < len(sig):
        j = i
        while sig[j] == 'a': j += 1
        if sig[j] in '({':
            depth = 0
            while True:
                depth += (sig[j] in '({') - (sig[j] in ')}')
                if depth == 0: break
                j += 1
        parts.append(sig[i:j + 1]); i = j + 1
    return parts

class In:
    def __init__(self, b): self.b, self.i = b, 0
    def pad(self, n): self.i += -self.i % n
    def take(self, n): self.i += n; return self.b[self.i - n:self.i]
    def get(self, kind):
        if kind in 'so': self.pad(4); s = self.take(self.get('u')).decode(); self.i += 1; return s
        if kind == 'g': s = self.take(self.take(1)[0]).decode(); self.i += 1; return s
        if kind in 'ub': self.pad(4); return struct.unpack('<I', self.take(4))[0]
        if kind == 'y': return self.take(1)[0]
        if kind == 'v': return self.get(self.get('g'))
        if kind[0] in '({': self.pad(8); return [self.get(k) for k in split(kind[1:-1])]
        if kind[0] == 'a':
            n = self.get('u')
            if kind[1] in '({': self.pad(8)
            end, out = self.i + n, []
            while self.i < end: out.append(self.get(kind[1:]))
            return out

bus = socket.socket(socket.AF_UNIX); bus.settimeout(20)
bus.connect(os.environ['DBUS_SESSION_BUS_ADDRESS'].split('path=')[1].split(',')[0])
bus.sendall(b'\0AUTH EXTERNAL ' + str(os.getuid()).encode().hex().encode() + b'\r\n')
assert bus.recv(100).startswith(b'OK'); bus.sendall(b'BEGIN\r\n')
serial = 0
def call(to, path, interface, member, signature='', *args):
    global serial
    serial += 1
    body, head = Out(), Out()
    for k, v in zip(split(signature), args): body.put(k, v)
    fields = [(1, ('o', path)), (2, ('s', interface)), (3, ('s', member)), (6, ('s', to))]
    if signature: fields.append((8, ('g', signature)))
    for k, v in zip('yyyyuu', (ord('l'), 1, 0, 1, len(body.b), serial)): head.put(k, v)
    head.put('a(yv)', fields); head.pad(8)
    bus.sendall(head.b + body.b)
def exactly(n):
    b = b''
    while len(b) < n:
        more = bus.recv(n - len(b))
        assert more, 'the bus went away'
        b += more
    return b
def hear():
    head = exactly(16); length, _, fields = struct.unpack('<III', head[4:])
    rest = fields + -fields % 8
    r = In(head + exactly(rest)); r.i = 12
    f = dict((k, v) for k, v in r.get('a(yv)'))
    b = In(exactly(length))
    return head[1], f, [b.get(k) for k in split(f.get(8, ''))]
def answer():
    while True:
        kind, f, args = hear()
        if f.get(5) == serial: return kind, f, args

call('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'Hello'); answer()
place, portal = '/org/freedesktop/portal/desktop', 'org.freedesktop.portal.Desktop'
options, closes, other = [], False, None
given = sys.argv[3:]
while given:
    one = given.pop(0)
    if one == '--close': closes = True; continue
    if one == '--close-of': other = given.pop(0); continue
    name, value = one.split('=', 1)
    if name in ('multiple', 'directory'): options.append((name, ('b', int(value))))
    elif name in ('current_folder', 'current_file'): options.append((name, ('ay', value.encode() + b'\0')))
    elif name == 'filters': options.append((name, ('a(sa(us))', [(f.split(':')[0], [(int('/' in p), p) for p in f.split(':')[1].split(',')]) for f in value.split(';')])))
    else: options.append((name, ('s', value)))
if other:
    call(portal, other, 'org.freedesktop.portal.Request', 'Close')
    print('closed' if answer()[0] == 2 else 'refused', flush=True); sys.exit()
call(portal, place, 'org.freedesktop.portal.FileChooser', sys.argv[1], 'ssa{sv}', '', sys.argv[2], options)
kind, f, args = answer()
if kind != 2: print('refused', f.get(4)); sys.exit(1)
print('asked', args[0], flush=True)
if closes:
    call(portal, args[0], 'org.freedesktop.portal.Request', 'Close')
    print('closed' if answer()[0] == 2 else 'refused', flush=True); sys.exit()
while True:
    kind, f, body = hear()
    if kind == 4 and f.get(3) == 'Response' and f.get(1) == args[0]:
        print('answered', body[0], *[u for k, v in body[1] if k == 'uris' for u in v], flush=True); break
