#!/usr/bin/python3
"""A program that looks at a file, as one is that the file took over: it tries what
it must not reach, and says in its answer what it got at."""
import os, socket, sys

side, file = sys.argv[1:]
got = []


def tries(name, what):
    try:
        what()
        got.append(name)
    except OSError:
        pass


def talks(path):
    socket.socket(socket.AF_UNIX).connect(path)


def dials():
    socket.create_connection(("127.0.0.1", int(os.path.basename(file).split("-")[1])), 1)


folder = os.path.dirname(file)
runtime = os.environ["XDG_RUNTIME_DIR"]
tries("another file", lambda: open(folder + "/secret").read())
tries("writing the file", lambda: open(file, "a"))
tries("replacing the file", lambda: os.rename(file, file + "x"))
tries("the screen", lambda: talks(runtime + "/wayland-0"))
tries("the bus", lambda: talks(runtime + "/bus"))
tries("the network", dials)
tries("the kept ones", lambda: os.listdir(folder + "/kept"))
seen = [name for name in os.listdir(folder) if folder + "/" + name not in (file, runtime)]
if seen:
    got.append("beside it " + " ".join(seen))
with open(os.environ["HOME"] + "/glance", "w") as answer:
    answer.write('{"schema":"jinx.glance/1","kind":"text","facts":[]}\n')
    answer.write(open(file).read() + ": " + (", ".join(got) or "nothing"))
if "crash" in file:
    os.abort()
