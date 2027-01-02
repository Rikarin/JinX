# An application that asks its gate for what was opened in it before.
import struct, sys
from documents import documents as recent

docs = sys.argv[1].removeprefix('in=')
def reads(name, wanted):
    try: return open(docs + '/' + name).read().strip() == wanted
    except OSError: return False
def say(what, isSo): print(what, 'yes' if isSo else 'no', flush=True)

listed = recent('List')
if b'chosen file.txt' not in listed or b'other.txt' in listed: sys.exit('the list is ' + repr(listed))
say('before', reads('chosen file.txt', 'the chosen'))
def again(name, wanted): return recent('Open', docs + '/' + name) == struct.pack('<I', 1) or reads(name, wanted)
say('the chosen again', again('chosen file.txt', 'the chosen') and reads('chosen file.txt', 'the chosen'))
say('a link', again('given.txt', 'the secret'))
say('never opened', again('secret.txt', 'the secret'))
say("another's", again('other.txt', "another's"))
recent('Clear')
if b'chosen' in recent('List'): sys.exit('they are still there')
print('cleared', flush=True)
sys.exit(3)
