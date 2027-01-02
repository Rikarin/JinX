# An application that is closed in, on the bus as any other: what it is told, what
# it is not, and the files that the user chooses for it.
import os, select, socket, struct, sys

# No path as it stands: those are files that it is opened with.
work, domain = sys.argv[1].removeprefix('in='), sys.argv[2]
bus = socket.socket(socket.AF_UNIX); bus.connect(os.environ['XDG_RUNTIME_DIR'] + '/bus')
bus.sendall(b'\0AUTH EXTERNAL ' + str(os.getuid()).encode().hex().encode() + b'\r\nNEGOTIATE_UNIX_FD\r\nBEGIN\r\n')
lines = b''
while lines.count(b'\r\n') < 2: lines += bus.recv(1)
print('negotiated', lines.split()[0].decode(), lines.split()[-1].decode(), flush=True)

def pad(data, n): return data + b'\0' * (-len(data) % n)
def text(value): return struct.pack('<I', len(value.encode())) + value.encode() + b'\0'
serial = 0
def send(to, path, interface, member, signature='', body=b''):
    global serial; serial += 1
    fields = b''
    for code, kind, value in ((1, 'o', path), (2, 's', interface), (3, 's', member), (6, 's', to)):
        fields = pad(fields, 8) + bytes([code, 1]) + kind.encode() + b'\0' + text(value)
    if signature: fields = pad(fields, 8) + bytes([8, 1]) + b'g\0' + bytes([len(signature)]) + signature.encode() + b'\0'
    bus.sendall(pad(struct.pack('<BBBBIII', 0x6c, 1, 0, 1, len(body), serial, len(fields)) + fields, 8) + body)
    return serial
held = b''
def heard():
    """The next message: its kind, and all of its bytes."""
    global held
    while True:
        if len(held) >= 16:
            body, _, fields = struct.unpack('<III', held[4:16])
            whole = 16 + (fields + 7) // 8 * 8 + body
            if len(held) >= whole:
                one, held = held[:whole], held[whole:]
                return one[1], one
        more = bus.recv(65536)
        if not more: sys.exit('the bus hung up')
        held += more
def ask(what, *call):
    send(*call)
    while True:
        kind, one = heard()
        if kind == 4: continue
        print(what, 'refused' if b'AccessDenied' in one else 'error' if kind == 3 else 'answered', flush=True)
        return one

SETTINGS = ('io.jinx.Settings', '/io/jinx/Settings', 'io.jinx.Settings')
PORTAL = ('org.freedesktop.portal.Desktop', '/org/freedesktop/portal/desktop')
BUS = ('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus')
ask('hello', *BUS, 'Hello')
ask('its-settings', *SETTINGS, 'List', 's', text(domain))
ask('the-desktops', *SETTINGS, 'List', 's', text('io.jinx.Desktop'))
ask('anothers', *SETTINGS, 'List', 's', text('io.jinx.Files'))
ask('dark', *PORTAL, 'org.freedesktop.portal.Settings', 'ReadOne', 'ss', pad(text('org.freedesktop.appearance'), 4) + text('color-scheme'))
ask('systemd', 'org.freedesktop.systemd1', '/org/freedesktop/systemd1', 'org.freedesktop.systemd1.Manager', 'ListUnits')
ask('names', *BUS, 'ListNames')
sound = os.path.dirname(os.environ['PIPEWIRE_REMOTE'])
print('sound', open(sound + '/whose').read().strip(), sorted(os.listdir(sound)), flush=True)
try: open(sound + '/mine', 'w'); print('writes where the sound is', flush=True)
except OSError: pass
if os.path.exists(work + '/run/jinx-sound'): print('sees all of the sound', flush=True)
print('shared', *sorted(os.listdir(os.environ['JINX_SHARED'])), flush=True)
open(os.environ['JINX_SHARED'] + '/was-here', 'w').close()
for path in ('/etc/machine-id', '/run/log/journal', '/var/log/journal'):
    if os.path.exists(path): print('sees the log', flush=True)
# The system's bus, in the place of the session's from here on; and back.
session, bus = bus, socket.socket(socket.AF_UNIX); bus.connect('/run/dbus/system_bus_socket')
bus.sendall(b'\0AUTH EXTERNAL ' + str(os.getuid()).encode().hex().encode() + b'\r\nBEGIN\r\n')
while not bus.recv(1) == b'\n': pass
ask('hello-system', *BUS, 'Hello')
ask('accounts', 'io.jinx.Accounts', '/io/jinx/Accounts', 'io.jinx.Accounts', 'List')
ask('systems-systemd', 'org.freedesktop.systemd1', '/org/freedesktop/systemd1', 'org.freedesktop.systemd1.Manager', 'ListUnits')
# Nobody is there, and it is the bus that says so.
ask('about', 'io.jinx.System', '/io/jinx/System', 'io.jinx.System', 'Release')
bus, held = session, b''

try: open(work + '/home/Documents/chosen file.txt'); print('there before it was chosen', flush=True)
except OSError: print('not there before', flush=True)
send(*BUS, 'AddMatch', 's', text("type='signal',interface='org.freedesktop.portal.Request'"))
send(*PORTAL, 'org.freedesktop.portal.FileChooser', 'OpenFile', 'ssa{sv}', pad(pad(text(''), 4) + text('Open'), 4) + struct.pack('<I', 0) + (b'' if (len(pad(text(''), 4) + text('Open')) + 3) // 4 * 4 + 4 & 7 == 0 else b'\0\0\0\0'))
while True:
    kind, one = heard()
    if kind == 4 and b'Response' in one: break
print('chosen', open(work + '/home/Documents/chosen file.txt').read().strip(), flush=True)
print('opened with', open(sys.argv[3]).read().strip(), flush=True)

# A picture of the screen, as another application. It sees the one it gets and not the
# one beside it.
options = pad(text('jinx-application') + b'\1s\0', 8) + text('io.jinx.Files')
send(*PORTAL, 'org.freedesktop.portal.Screenshot', 'Screenshot', 'sa{sv}', pad(text(''), 4) + struct.pack('<II', len(options), 0) + options)
while True:
    kind, one = heard()
    if kind == 4 and b'Response' in one: break
pictures = work + '/home/.cache/jinx/captures/'
print('picture', open(pictures + 'one.png').read().strip() if b'captures/one.png' in one else 'refused', flush=True)
try: open(pictures + 'two.png'); print('sees another picture', flush=True)
except OSError: pass
ask('the-shell', 'io.jinx.Capture', '/io/jinx/Capture', 'io.jinx.Capture', 'Take')
sys.exit(3)
