#!/usr/bin/env python3
"""Presses keys in the compositor, each by the code a keyboard has for it:
press.py Down Right Super+2. wtype gives the keys codes of its own, of which the
first is Escape's to a client that goes by codes, as Platform does."""
import os, socket, struct, sys, tempfile, time

CODES = {"Escape": 1, "Tab": 15, "Return": 28, "Up": 103, "Left": 105, "Right": 106, "Down": 108, "[": 26, "]": 27, ".": 52, "n": 49}
CODES.update({str(digit): digit + 1 for digit in range(1, 10)})
# Its code, and its bit among the modifiers.
MODIFIERS = {"Shift": (42, 1), "Ctrl": (29, 4), "Super": (125, 64)}

wire = socket.socket(socket.AF_UNIX)
wire.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ.get("WAYLAND_DISPLAY", "wayland-0")))


def send(thing, opcode, body=b"", files=()):
    data = struct.pack("=IHH", thing, opcode, 8 + len(body)) + body
    socket.send_fds(wire, [data], files) if files else wire.sendall(data)


def text(value):
    data = value.encode() + b"\0"
    return struct.pack("=I", len(data)) + data + b"\0" * (-len(data) % 4)


def events():
    """Those there are until the display answers a sync."""
    global last
    last += 1
    send(1, 0, struct.pack("=I", last))
    data = b""
    while True:
        while len(data) < 8 or len(data) < struct.unpack_from("=H", data, 6)[0]:
            more = wire.recv(65536)
            if not more:
                sys.exit("press.py: the compositor is gone")
            data += more
        thing, opcode, size = struct.unpack_from("=IHH", data)
        if thing == 1 and opcode == 0:
            sys.exit(f"press.py: {data[8:size]}")
        if thing == last:
            return
        yield thing, opcode, data[8:size]
        data = data[size:]


# A number for each thing, one after the other: 2 is the registry, 3 the first
# sync, 4 the seat, 5 the manager and 6 the keyboard.
last = 2
send(1, 1, struct.pack("=I", 2))
found = {}
for thing, opcode, body in events():
    if thing == 2 and opcode == 0:
        size = struct.unpack_from("=I", body, 4)[0]
        found[body[8:8 + size - 1].decode()] = struct.unpack_from("=I", body)[0]
for name, thing in (("wl_seat", 4), ("zwp_virtual_keyboard_manager_v1", 5)):
    send(2, 0, struct.pack("=I", found[name]) + text(name) + struct.pack("=II", 1, thing))
send(5, 0, struct.pack("=II", 4, 6))
last = 6
keymap = b"""xkb_keymap {
xkb_keycodes { include "evdev+aliases(qwerty)" };
xkb_types { include "complete" };
xkb_compat { include "complete" };
xkb_symbols { include "pc+us+inet(evdev)" };
};\0"""
with tempfile.TemporaryFile() as file:
    file.write(keymap)
    file.flush()
    send(6, 0, struct.pack("=II", 1, len(keymap)), [file.fileno()])


def key(code, state):
    send(6, 1, struct.pack("=III", int(time.monotonic() * 1000) & 0xFFFFFFFF, code, state))


list(events())
for chord in sys.argv[1:]:
    *held, name = chord.split("+")
    bits = sum(MODIFIERS[one][1] for one in held)
    for one in held:
        key(MODIFIERS[one][0], 1)
    send(6, 2, struct.pack("=IIII", bits, 0, 0, 0))
    key(CODES[name], 1)
    key(CODES[name], 0)
    for one in held:
        key(MODIFIERS[one][0], 0)
    send(6, 2, struct.pack("=IIII", 0, 0, 0, 0))
    # Each is heard before the next.
    list(events())
    time.sleep(0.15)
