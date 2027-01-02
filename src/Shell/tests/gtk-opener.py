# A GTK application, as those that are not ours: it saves a file where the user says,
# and then opens the one that they choose.
# usage: gtk-opener.py <folder that it begins in>
import sys
import gi
gi.require_version('Gtk', '4.0')
from gi.repository import Gio, GLib, Gtk

def say(*words): print(*words, flush=True)
def ended(what, error):
    say(what, 'failed:', error.message)
    app.quit()

def saved(dialog, result):
    try: file = dialog.save_finish(result)
    except GLib.Error as error: return ended('saving', error)
    file.replace_contents(b'from GTK\n', None, False, Gio.FileCreateFlags.NONE, None)
    say('saved', file.get_path())
    texts = Gtk.FileFilter(); texts.set_name('Texts'); texts.add_pattern('*.txt')
    opening = Gtk.FileDialog(title='Open a Text', default_filter=texts, initial_folder=folder)
    opening.open(window, None, opened)

def opened(dialog, result):
    try: file = dialog.open_finish(result)
    except GLib.Error as error: return ended('opening', error)
    say('opened', file.get_path(), file.load_contents(None)[1].decode().strip())
    app.quit()

def began(_):
    global window
    window = Gtk.ApplicationWindow(application=app, title='not ours', default_width=400, default_height=300)
    window.present()
    Gtk.FileDialog(title='Save a Text', initial_name='from gtk.txt', initial_folder=folder).save(window, None, saved)

folder = Gio.File.new_for_path(sys.argv[1])
app = Gtk.Application(application_id='org.example.NotOurs')
app.connect('activate', began)
app.run([])
