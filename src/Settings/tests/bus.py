"""A connection to the session's bus for the tests, with nothing but Python: call,
signal, hear and answer. A file goes as the number that it has in `files`, and comes as
the open one."""
import os, socket, struct

class Out:
    def __init__(self): self.b = b''
    def pad(self, n): self.b += b'\0' * (-len(self.b) % n)
    def put(self, kind, v):
        if kind in 'so': self.pad(4); v = v.encode(); self.b += struct.pack('<I', len(v)) + v + b'\0'
        elif kind == 'g': self.b += bytes([len(v)]) + v.encode() + b'\0'
        elif kind in 'ubhi': self.pad(4); self.b += struct.pack('<i' if kind == 'i' else '<I', v)
        elif kind == 'x': self.pad(8); self.b += struct.pack('<q', v)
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
        if kind in 'ubi': self.pad(4); return struct.unpack('<i' if kind == 'i' else '<I', self.take(4))[0]
        if kind in 'xd': self.pad(8); return struct.unpack('<' + {'x': 'q', 'd': 'd'}[kind], self.take(8))[0]
        if kind == 'h': self.pad(4); self.take(4); return came.pop(0)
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
assert bus.recv(100).startswith(b'OK'); bus.sendall(b'NEGOTIATE_UNIX_FD\r\n')
assert bus.recv(100).startswith(b'AGREE'); bus.sendall(b'BEGIN\r\n')
serial, came = 0, []
def send(kind, fields, signature, args, flags=0, files=()):
    global serial
    serial += 1
    body, head = Out(), Out()
    for k, v in zip(split(signature), args): body.put(k, v)
    if signature: fields = fields + [(8, ('g', signature))]
    if files: fields = fields + [(9, ('u', len(files)))]
    for k, v in zip('yyyyuu', (ord('l'), kind, flags, 1, len(body.b), serial)): head.put(k, v)
    head.put('a(yv)', fields); head.pad(8)
    if files: socket.send_fds(bus, [head.b + body.b], files)
    else: bus.sendall(head.b + body.b)
def call(to, path, interface, member, signature='', *args, files=()):
    send(1, [(1, ('o', path)), (2, ('s', interface)), (3, ('s', member)), (6, ('s', to))], signature, args, files=files)
def signal(path, interface, member, signature='', *args):
    send(4, [(1, ('o', path)), (2, ('s', interface)), (3, ('s', member))], signature, args, 1)
def exactly(n):
    b = b''
    while len(b) < n:
        more, files, _, _ = socket.recv_fds(bus, n - len(b), 8)
        came.extend(files)
        assert more, 'the bus went away'
        b += more
    return b
def hear():
    head = exactly(16); length, _, fields = struct.unpack('<III', head[4:])
    rest = fields + -fields % 8
    r = In(head + exactly(rest)); r.i = 12
    f = dict((k, v) for k, v in r.get('a(yv)'))
    f['serial'] = struct.unpack('<I', head[8:12])[0]
    b = In(exactly(length))
    return head[1], f, [b.get(k) for k in split(f.get(8, ''))]
def answer():
    while True:
        kind, f, args = hear()
        if f.get(5) == serial: return kind, f, args

call('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'Hello'); answer()
