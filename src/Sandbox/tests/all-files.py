# What sees all files: it does with them what the user can, and has no other way
# out than any application.
import ctypes, errno, os, socket, subprocess, sys

work, keeper = sys.argv[1], int(sys.argv[2])
home = work + '/home'

def tries(what, do):
    try: said = do()
    except OSError as error: print('closed', what, flush=True); return
    print('OPEN', what, said, flush=True)

def does(what, do):
    try: do(); print('can', what, flush=True)
    except OSError as error: print('CANNOT', what, error, flush=True)

libc = ctypes.CDLL(None, use_errno=True)
def call(*of):
    if libc.syscall(*of) < 0: raise OSError(ctypes.get_errno(), 'refused')
# No call to the kernel: one of a number that is none ends a program on x86_64.
def nothing(): raise OSError(errno.ENOENT, 'nothing there')
def over(path): 
    one = socket.socket(socket.AF_UNIX); one.connect(path)

print('home', os.environ['HOME'], os.getcwd(), flush=True)
does('read', lambda: open(home + '/secret').read())
does('write', lambda: open(home + '/Documents/made', 'w').write('made'))
# To another folder is a move and no copy: all is one disk still.
does('move', lambda: os.rename(home + '/Documents/made', home + '/Trash/made'))
does('link', lambda: os.link(home + '/Trash/made', home + '/Documents/linked'))
does('see-the-disk', lambda: os.listdir('/usr/bin') and os.listdir('/var') and os.listdir('/tmp'))
does('run', lambda: subprocess.run(['true'], check=True))

tries('sockets-of-the-session', lambda: over(work + '/run/other'))
tries('sockets-of-the-system', lambda: [one for one in os.listdir('/run') if one != 'user'] or nothing())
tries('kernel', lambda: os.listdir('/sys') or nothing())
tries('disks', lambda: [one for one in os.listdir('/dev') if one not in ('null', 'zero', 'full', 'random', 'urandom', 'shm')] or nothing())
tries('keeper', lambda: os.kill(keeper, 0))
tries('its-environment', lambda: open('/proc/1/environ').read())
tries('internet', lambda: socket.socket(socket.AF_INET))
tries('no-file', lambda: over('\0jinx-escape-test'))
tries('namespace', lambda: os.unshare(0x10000000) if hasattr(os, 'unshare') else call({'aarch64': 97, 'x86_64': 272}[os.uname().machine], 0x10000000))
tries('chroot', lambda: os.chroot('/tmp'))
tries('root', lambda: subprocess.run(['/usr/bin/id-as-root', '-u'], capture_output=True, text=True).stdout.strip() == '0' or nothing())
sys.exit(7)
