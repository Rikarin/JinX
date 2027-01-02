# How an application asks its gate for the files it had before.
import os, socket, struct, sys

bus = socket.socket(socket.AF_UNIX); bus.connect(os.environ['XDG_RUNTIME_DIR'] + '/bus')
bus.sendall(b'\0AUTH EXTERNAL ' + str(os.getuid()).encode().hex().encode() + b'\r\nBEGIN\r\n')
while not bus.recv(1) == b'\n': pass

def pad(data, n): return data + b'\0' * (-len(data) % n)
def text(value): return struct.pack('<I', len(value.encode())) + value.encode() + b'\0'
def exactly(count):
    data = b''
    while len(data) < count: data += bus.recv(count - len(data)) or sys.exit('the bus hung up')
    return data
serial = 0
def ask(to, path, member, *arguments):
    """The body of the answer; nothing where it was refused."""
    global serial; serial += 1
    fields, body = b'', b''
    for one in arguments: body = pad(body, 4) + text(one)
    for code, kind, value in ((1, 'o', path), (2, 's', to), (3, 's', member), (6, 's', to)):
        fields = pad(fields, 8) + bytes([code, 1]) + kind.encode() + b'\0' + text(value)
    if arguments: fields = pad(fields, 8) + bytes([8, 1]) + b'g\0' + bytes([len(arguments)]) + b's' * len(arguments) + b'\0'
    bus.sendall(pad(struct.pack('<BBBBIII', 0x6c, 1, 0, 1, len(body), serial, len(fields)) + fields, 8) + body)
    while True:
        head = exactly(16)
        size, _, fields = struct.unpack('<III', head[4:])
        exactly((fields + 7) // 8 * 8)
        body = exactly(size)
        if head[1] != 4: return body if head[1] == 2 else None
def documents(member, *arguments): return ask('io.jinx.Documents', '/io/jinx/Documents', member, *arguments)

ask('org.freedesktop.DBus', '/org/freedesktop/DBus', 'Hello')
