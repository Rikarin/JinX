# An application that looks around in the local network, by the system's bus and past it.
import os, socket, struct, sys

def pad(data, n): return data + b'\0' * (-len(data) % n)
def text(value): return struct.pack('<I', len(value.encode())) + value.encode() + b'\0'
bus = socket.socket(socket.AF_UNIX); bus.connect('/run/dbus/system_bus_socket'); bus.settimeout(20)
bus.sendall(b'\0AUTH EXTERNAL ' + str(os.getuid()).encode().hex().encode() + b'\r\nBEGIN\r\n')
while not bus.recv(1) == b'\n': pass
serial = 0
def exactly(count):
    data = b''
    while len(data) < count:
        more = bus.recv(count - len(data))
        if not more: sys.exit('the bus hung up')
        data += more
    return data
def ask(what, to, path, interface, member, signature='', body=b''):
    global serial; serial += 1
    fields = b''
    for code, kind, value in ((1, 'o', path), (2, 's', interface), (3, 's', member), (6, 's', to)):
        fields = pad(fields, 8) + bytes([code, 1]) + kind.encode() + b'\0' + text(value)
    if signature: fields = pad(fields, 8) + bytes([8, 1]) + b'g\0' + bytes([len(signature)]) + signature.encode() + b'\0'
    bus.sendall(pad(struct.pack('<BBBBIII', 0x6c, 1, 0, 1, len(body), serial, len(fields)) + fields, 8) + body)
    while True:
        head = exactly(16)
        length, _, size = struct.unpack('<III', head[4:])
        rest = exactly((size + 7) // 8 * 8 + length)
        if head[1] == 4: continue
        if what: print(what, 'refused' if b'AccessDenied' in rest else 'error' if head[1] == 3 else 'answered', flush=True)
        return

NEARBY = ('io.jinx.Nearby', '/io/jinx/Nearby', 'io.jinx.Nearby')
ask(None, 'org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'Hello')
ask('how it is called', *NEARBY, 'State')
ask('who is there', *NEARBY, 'Services', 'sx', pad(text('_ipp._tcp'), 8) + struct.pack('<q', 0))
ask('its own name', *NEARBY, 'Rename', 's', text('Mine'))
ask('avahi', 'org.freedesktop.Avahi', '/', 'org.freedesktop.Avahi.Server', 'GetHostName')
try:
    socket.socket(socket.AF_INET, socket.SOCK_DGRAM).sendto(b'x', ('224.0.0.251', 5353))
    print('says so itself answered', flush=True)
except OSError: print('says so itself refused', flush=True)
sys.exit(3)
