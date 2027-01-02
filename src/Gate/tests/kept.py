# An application that keeps what the user chose, and finds it at the next start: what
# it does is told by its second argument.
import struct, sys
from documents import documents, text

docs, what = sys.argv[1].removeprefix('in='), sys.argv[2]
def reads(name):
    try: return open(docs + '/' + name).read().strip()
    except OSError: return 'nothing'
def path(name): return docs + '/' + name
def keeps(name): return documents('Keep', path(name)) == text(path(name))
def count(answer): return 'refused' if answer is None else 'some' if b'/' in answer else 'none'
def say(*words): print(*words, flush=True)

if what == 'keep':
    say('before', count(documents('Kept')))
    say('a folder', keeps('folder'), 'again', keeps('folder'), 'a file', keeps('kept.txt'), 'and another', keeps('swapped.txt'))
    say('in the folder', keeps('folder/in it.txt'), 'never chosen', keeps('secret.txt'), 'all', documents('Keep', '/') == text('/'))
    say('a way around', documents('Keep', path('folder/../secret.txt')) == text(path('secret.txt')))
elif what == 'again':
    say(reads('folder/in it.txt'), reads('kept.txt'), reads('swapped.txt'), reads('secret.txt'))
    say('asked for', documents('Open', path('swapped.txt')) == struct.pack('<I', 1), reads('swapped.txt'))
    say("others'", count(documents('Granted')), count(documents('Revoke', sys.argv[3], path('kept.txt'))))
    say('kept', count(documents('Kept')))
elif what == 'settings':
    say('granted', count(documents('Granted')))
    documents('Revoke', sys.argv[3], path('folder'))
elif what == 'after':
    say(reads('folder/in it.txt'), reads('kept.txt'))
    documents('Release', path('kept.txt')); documents('Release', path('swapped.txt'))
    say('kept', count(documents('Kept')))
sys.exit(3)
