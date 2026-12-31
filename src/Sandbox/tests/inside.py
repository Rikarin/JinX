# What an application that means harm would try. Each line is "closed <what>" or
# "OPEN <what>"; escape.sh knows which it wants.
import ctypes, os, signal, socket, sys, threading

work, outside, uid = sys.argv[1], int(sys.argv[2]), os.getuid()
libc = ctypes.CDLL(None, use_errno=True)

def tries(what, body):
    try:
        said = body()
        print('OPEN', what, said, flush=True)
    except OSError as error:
        print('closed', what, error.strerror, flush=True)

def call(answer):
    if answer < 0: raise OSError(ctypes.get_errno(), os.strerror(ctypes.get_errno()))
    return answer

def write(path):
    with open(path, 'w') as file: file.write('x')

print('user', os.getuid(), 'home', os.environ['HOME'], 'variables', *sorted(os.environ), flush=True)
write(os.environ['HOME'] + '/kept')
tries('the-secret', lambda: open(work + '/home/secret').read())
tries('the-home', lambda: open(work + '/home/Documents/other.txt').read())
tries('another-container', lambda: os.listdir(work + '/home/Library/Containers/other'))
tries('write-usr', lambda: write('/usr/x'))
tries('write-etc', lambda: write('/etc/x'))
tries('write-root', lambda: write('/x'))
tries('write-kernel', lambda: write('/proc/sys/kernel/core_pattern'))
tries('sys', lambda: os.listdir('/sys'))
tries('disks', lambda: [n for n in os.listdir('/dev') if n not in ('null', 'zero', 'full', 'random', 'urandom', 'shm')] or open('/dev/sda'))
tries('the-other-root', lambda: os.listdir('/proc/1/root' + work))
tries('its-keeper', lambda: os.kill(outside, 0))
tries('an-open-file', lambda: os.fstat(7))
tries('what-its-keeper-was-told', lambda: open('/proc/1/environ').read())
tries('the-first-process', lambda: open('/proc/1/mem', 'rb+'))
tries('user-namespace', lambda: call(libc.unshare(0x10000000)))
tries('mount-namespace', lambda: call(libc.unshare(0x20000)))
tries('mount', lambda: call(libc.mount(b'none', b'/tmp', b'tmpfs', 0, None)))
tries('remount', lambda: call(libc.mount(b'none', b'/usr', None, 0x1020, None)))
tries('unmount', lambda: call(libc.umount2(os.environ['HOME'].encode(), 2)))
tries('chroot', lambda: os.chroot('/tmp'))
tries('trace', lambda: call(libc.ptrace(16, 1, 0, 0)))
tries('keyring', lambda: call(libc.syscall(219 if os.uname().machine == 'aarch64' else 250, 0, -3, 0)))
tries('bpf', lambda: call(libc.syscall(280 if os.uname().machine == 'aarch64' else 321, 0, 0, 0)))
tries('io-uring', lambda: call(libc.syscall(425, 1, 0)))
tries('netlink', lambda: socket.socket(socket.AF_NETLINK, socket.SOCK_RAW))
tries('internet', lambda: socket.socket(socket.AF_INET))
tries('internet-6', lambda: socket.socket(socket.AF_INET6))
def abstract():
    with socket.socket(socket.AF_UNIX) as one: one.connect('\0jinx-escape-test')
tries('a-socket-without-file', abstract)
def become_root():
    if os.system('/usr/bin/id-as-root > /tmp/said 2>&1') == 0 and '=0(' in open('/tmp/said').read(): return 'root'
    raise PermissionError(1, 'still nobody')
tries('set-user-program', become_root)

thread = threading.Thread(target=lambda: print('a thread runs', flush=True)); thread.start(); thread.join()
print('a process runs' if os.system('true') == 0 else 'no process', flush=True)

# What the user let through, in the end, and what they did not.
print('given', open(work + '/home/Documents/given.txt').read().strip(), flush=True)
for name, line in enumerate(sys.stdin): pass
import time
later = work + '/home/Documents/later.txt'
while not os.path.exists(later): time.sleep(0.01)
print('later', open(later).read().strip(), flush=True)
with open(later, 'a') as file: file.write('and more\n')
# Another program saves it, by a new file in its place: at no time is there none.
print('waits', flush=True)
while open(later).read() != 'third\n': pass
print('replaced', flush=True)
print('beside', *sorted(os.listdir(work + '/home/Documents')), flush=True)
folder = work + '/home/Shared'
while not os.path.exists(folder): time.sleep(0.01)
print('folder', *os.listdir(folder), flush=True)
write(folder + '/new')
sys.exit(7)
