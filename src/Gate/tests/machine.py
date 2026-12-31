# What may ask what the machine does: it is told that, and no more.
import json, os, socket, sys

victim = sys.argv[1]
gate = socket.socket(socket.AF_UNIX); gate.connect(os.environ['JINX_MACHINE'])
answers = gate.makefile()

def ask(*words):
    gate.sendall((json.dumps(words) + '\n').encode())
    return json.loads(answers.readline())

def can(what, answer): print(what, 'no' if answer is None else 'yes', flush=True)

print('sees it itself', 'yes' if os.path.exists(f'/proc/{victim}') and 'sleep' in open(f'/proc/{victim}/cmdline').read() else 'no', flush=True)
line = ask('read', f'/proc/{victim}/stat')
can('stat', line)
started = line[0].rpartition(')')[2].split()[19]
can('command', ask('read', f'/proc/{victim}/cmdline'))
can('environment', ask('read', f'/proc/{victim}/environ'))
can('folder', ask('list', f'/proc/{victim}/cwd'))
can('files', ask('opened', victim))
can('nonsense', ask('end', '-1', started))
# One of its number that began at another time: nothing is done, and it is gone.
ended = ask('kill', victim, str(int(started) + 1))
can('end of another', ended)
if ended is not None: can('still there', ask('read', f'/proc/{victim}/stat'))
can('end', ask('end', victim, started))
sys.exit(3)
