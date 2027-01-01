"""A GTK window that copies, and then says what there is to paste.
usage: gtk-copier.py <name> copy <text> <html> <picture> <file to name>
       gtk-copier.py <name> paste <folder>"""
import sys
import gi
gi.require_version("Gdk", "4.0")
gi.require_version("Gtk", "4.0")
from gi.repository import Gdk, Gio, GLib, GObject, Gtk

name, does, *its = sys.argv[1:]
# What its window is called by.
GLib.set_prgname(name)


def say(line):
    print(line, flush=True)


def copy(window):
    text, html, picture, file = its
    read = lambda path: GLib.Bytes.new(open(path, "rb").read())
    union = Gdk.ContentProvider.new_union([
        # First: a file is a text as well, its path.
        Gdk.ContentProvider.new_for_value(open(text).read()),
        Gdk.ContentProvider.new_for_bytes("text/html", read(html)),
        Gdk.ContentProvider.new_for_value(GObject.Value(Gdk.Texture, Gdk.Texture.new_from_filename(picture))),
        Gdk.ContentProvider.new_for_value(Gdk.FileList.new_from_list([Gio.File.new_for_path(file)])),
    ])
    say("copied" if window.get_clipboard().set_content(union) else "not copied")


def paste(clipboard):
    formats = clipboard.get_formats().to_string()
    say(formats)
    if clipboard.is_local() or not formats.strip("{ }"):
        return
    folder = its[0]

    def text(board, result):
        open(f"{folder}/text", "w").write(board.read_text_finish(result) or "")
        board.read_texture_async(None, texture)

    def texture(board, result):
        try:
            board.read_texture_finish(result).save_to_png(f"{folder}/picture")
        except GLib.Error as error:
            say(f"no picture: {error.message}")
        board.read_value_async(Gdk.FileList, 0, None, files)

    def files(board, result):
        try:
            paths = [file.get_path() for file in board.read_value_finish(result).get_files()]
            open(f"{folder}/files", "w").write("\n".join(paths))
        except GLib.Error as error:
            say(f"no files: {error.message}")
        board.read_async(["text/html"], 0, None, html)

    def html(board, result):
        try:
            stream, _ = board.read_finish(result)
            open(f"{folder}/html", "wb").write(stream.read_bytes(1 << 20).get_data())
        except GLib.Error as error:
            say(f"no html: {error.message}")
        say("pasted")

    clipboard.read_text_async(None, text)


def activate(app):
    window = Gtk.Window(application=app, title=name, default_width=300, default_height=200)
    window.set_decorated(False)
    if does == "copy":
        click = Gtk.GestureClick()
        click.connect("pressed", lambda *_: copy(window))
        window.add_controller(click)
    else:
        window.get_clipboard().connect("changed", paste)
    window.present()
    say("shown")


app = Gtk.Application(application_id=f"org.example.{name}", flags=Gio.ApplicationFlags.NON_UNIQUE)
app.connect("activate", activate)
app.run([])
