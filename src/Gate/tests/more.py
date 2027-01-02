# What may read the system's log: it sees that, and still nothing of the user's.
import os, socket, sys

def can(what, do):
    try: do(); print(what, 'yes', flush=True)
    except OSError: print(what, 'no', flush=True)

print('shared', *sorted(os.listdir(os.environ['JINX_SHARED'])), flush=True)
print('sound', open(os.path.dirname(os.environ['PIPEWIRE_REMOTE']) + '/whose').read().strip(), flush=True)
can('the log', lambda: os.stat('/etc/machine-id') and os.listdir('/var/log/journal'))
can('to write it', lambda: open('/var/log/journal/mine', 'w'))
can("the user's files", lambda: os.listdir(sys.argv[1].removeprefix('in=') + '/home/Documents'))
can('network', lambda: socket.socket(socket.AF_INET))
sys.exit(3)
