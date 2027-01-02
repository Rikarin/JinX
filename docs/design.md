# Design

What JinX is made of, and which decisions are settled. The proof of concept's
[plan](https://github.com/Rikarin/trinix2/tree/dd99e07/docs/plan) goes much
deeper into each subject and is still the reference for behavior. It assumes
C#, PowerShell and Vixen; where it does, this page wins.

"Phase N" in a comment refers to that plan's
[roadmap](https://github.com/Rikarin/trinix2/blob/dd99e07/docs/plan/17-roadmap.md).

## Layers

| Layer | Made of |
|---|---|
| Applications | Sable and [Anbu](https://github.com/SableLang/Anbu), one signed `.app` bundle each. The IDE is [Den](https://github.com/SableLang/Den) |
| Desktop | The shell (menu bar, dock, notifications, lock screen), in Sable and Anbu |
| Compositor | Sable, on wlroots |
| SDK | [Platform](https://github.com/SableLang/Platform) for windows, input, clipboard, audio and dialogs, and JinX's own service contracts |
| Services | Sable daemons, started by systemd, reached over D-Bus |
| Base | Linux, systemd, glibc, Mesa and the rest of `base/recipes`, cross-built from source |

## Decisions

**Sable is the language.** It takes the place of C# everywhere, and of C and
C++ wherever we would otherwise write our own. Upstream projects stay in the
language they are in: rewriting the kernel, systemd, wlroots or Mesa is not a
goal.

**The compositor calls wlroots directly.** The binding is generated from
wlroots' own headers by `sable bindgen` as the compositor is built, so struct
layouts follow the pinned version. The proof of concept had 2,000 lines of C in
between, because C# could not reach wlroots' structs and listeners. Sable can,
and `src/Compositor` has no C. It serves JinX's own protocols, `jinx-shell-v1`,
`jinx-menu-v1` and `jinx-desktop-v1`, in Sable too: as it is built,
`src/ProtocolScanner` turns their XML into Sable for the server and for a
client, as wayland-scanner does into C.

**The compositor draws the shadow, the application its title bar.** An
application says through `jinx-shell-v1` where its title bar, edges and close
button are, and the compositor does the dragging, the resizing and the clicking,
so a window can be moved even while its application hangs. The protocol's
capabilities name only what is drawn: a shadow. Blur is not drawn yet.

**The compositor rounds the corners of every window,** by the same 10 pixels,
whether its application knows JinX or not, and none can ask for others: left to
applications, no two would be alike. One that fills the screen has them too.
wlroots draws nothing but rectangles, so the compositor has a renderer around
wlroots' own: it keeps the pixels behind a window's corners, lets the window be
drawn, and puts them back outside of the curve. wlroots must then draw what is
hidden behind windows too, which about doubles the time a frame takes, to
0.7 ms with five windows on a screen of 1280 by 720. A GPU does the same in a way
of its own.

**The compositor draws with the GPU where there is one,** with GLES 2, and else
with the processor, through pixman. It finds out by itself, and its journal says
which. A program that stands in for a GPU is not one: ours for the processor is
quicker. GLES and not Vulkan, since round corners, glass and the animations are
drawn in the middle of what wlroots draws, and only GLES draws at once. Both ways
draw the same picture, by two sets of code that `jinx-compositor --compare` draws
with and compares; a change to the look of one is a change to both. After a reset
of the GPU the compositor makes another renderer. No application ends, but windows
and the desktop are clear until their programs draw them again
([#151](https://github.com/Rikarin/JinX/issues/151)).

**99 of 100 frames take at most half the time there is for one:** 8 ms at 60 Hz and
4 ms at 120 Hz, from when the screen asks for a frame until it is drawn. The other
half is for an application to answer in. This is for real machines; none has been
measured yet. The compositor counts what each frame took, by the GPU's own clock
where it has one, and says it in the journal at
`systemctl kill -s HUP jinx-compositor`.

For now Anbu's windows do this with what every Wayland compositor has: Platform
draws the bar and its buttons and asks for a move or a resize at a press, which
works on other desktops too. A window whose application hangs then stays where
it is, until `platform-wayland` speaks `jinx-shell-v1`. A window that does not
speak it still gets a shadow.

**A client cannot watch or type for another.** The protocols for a virtual
keyboard, a virtual pointer and copies of the screen are served only with
`--testing`, which the unit does not have.

**What is copied outlives its application, and only who is typed in can read it.**
On Wayland it is the application's to give, and gone with it. The compositor reads it
as it is copied, up to 64 MB, and gives it itself once the application has ended: a
text by all its names, one format of a picture (PNG where there is one), and nothing
that had not come whole. What a password manager marks as one is not read. There is
no protocol by which a program without the keyboard is told what was copied, and so
no history of it.

**An application takes the focus only for what the user did in it.** It may have
another activated (`xdg-activation`) for a press or a key that was its own while
it had the focus. Without one the request is refused, not shown as a wish. A game
may hold the pointer (`pointer-constraints`) while its window is the active one
and has the pointer, so Command-Tab always takes it back. Any window may keep the
screen on for as long as it is seen (`idle-inhibit`), but only the shell is told
when the user does nothing (`ext-idle-notify`).

**A service is a contract, written once.** It is a protocol in Sable marked
`@service`, and [`src/DBus`](../src/DBus/README.md) writes the client and the
server of it as it is built, so neither can drift from the other. What cannot
work over D-Bus is an error where it is written: a method that does not wait or
cannot fail, a value that would be read at once, a type that cannot cross, and a
question whether something is allowed, since the only answer that holds is the
service's refusal. The contracts that applications use are in `src/Services`,
apart from what answers them. The SDK asks by them and hands out values of its
own, such as `SystemRelease`: D-Bus is no part of its API. Who calls is told by the bus, never by an argument. The
library is Sable down to the socket, without libdbus, and stays in this
repository. An open file can be handed over in a call or an answer, so that a service
opens one for a program that may not. A refusal for the lack of a permission names one
of those an application can ask for, which is no text but an entry of the list.

**A service runs only while it is asked.** Each is a unit of its own with an
account of its own, which no unit enables: the system's bus has systemd start it
for the first call, and [`src/ServiceHost`](../src/ServiceHost/README.md) stops
it once nobody has called for a time. As it stops it gives its name back first
and then answers what was asked until there, so a call never falls in between.
Its log goes to the journal as fields, and a line written while a call is
answered says who asked for what. The first is `jinx-system-info`, which says
what system this is.

**What confines and what unlocks is in the base.** systemd is built with seccomp,
so what a unit says of system calls and sockets is kept. Before, those lines did
nothing. It also has cryptsetup, TPM 2 and FIDO2, for an encrypted `/data`. The
kernel has Landlock, dm-crypt, signed dm-verity, a TPM and WireGuard. Together
this is 6.6 MB in the image without the kernel: 5.5 MB for eight libraries and
their programs, and 1.1 MB in systemd. libfido2 needs libudev and systemd needs
libfido2, so libudev is built first, by itself, from systemd's source.

**Accounts of people are systemd's user records,** on `/data`, since `/etc`
cannot be written. Only the image's own accounts are in `/etc/passwd`.
`/etc/userdb` leads to the records, and glibc finds them through `nss-systemd`,
so every program knows them without a daemon. `jinx-accounts` adds, changes and
removes people (`io.jinx.Accounts`). The bus says who asks: root may do it all,
anyone gives themselves another password by the old one, and the rest takes an
administrator's yes. A folder stays when its owner goes, unless it is to go as
well, and as long as it is there nobody gets its number.

**An administrator says yes with their own password, as on a Mac.** What asks is
`jinx-approval` (`src/Approvals`), which is ours and answers under polkit's name
on the bus. So systemd's own services ask it, `systemctl restart` among them, and
neither polkit, its JavaScript nor GLib is in the system. An action is described
in polkit's files, those of systemd and `io.jinx.*` for ours.

- An administrator is a member of `wheel`, or has it in their record. Their name
  is filled in and they type their password. Anyone else types the name and
  password of an administrator.
- The shell draws the dialog over a darker screen, with the keyboard. It says
  which program asks, found out by the system, and what for. The shell does not
  check the password. It hands it to the service, by a socket on which only root
  connects, and a small program of its own asks PAM (`jinx-check-password`).
- One yes is for one action, and none is remembered for some minutes, during which any
  other program could use it. The exception is the lock of a settings pane:
  it opens the pane's own actions for that window's connection, until it is
  locked again or the window closes. Actions of systemd cannot be unlocked, as
  whoever may start any unit is root.
- After three wrong passwords, after 110 seconds, or when the program that asked
  has gone, the answer is no. One question is open at a time.
- A terminal asks in the terminal. `sudo` is a front for systemd's `run0`: it
  has no more rights than who calls it, and no program in the system is setuid
  for it. It takes `-u`, `-g`, `-D`, `-n`, `-i` and `-s`.
- A password typed into the shell could be read by a program of the same user
  that debugs it. The kernel has Yama, by which a program debugs only what it
  started.

A fingerprint is a module of PAM and comes once there is a reader to try it with.

**System Settings asks as any application can.** `src/SystemSettings` has a pane
for each service that has something to set, today how the desktop looks, who
uses the computer and what it is, and none that would do nothing. All that a
pane does goes through the SDK (`SystemAppearance`, `People`, `SystemRelease`),
whose contracts are in `src/Services`. Its sidebar has the panes and a field
that searches them; General leads to About and Storage, which have a button back
to it. The lock is at the foot of the pane whose changes take an administrator,
at the right, and is the window's connection to the bus. It is locked again by a
click, when the window closes (`App.ended`, since a program that still waits for
something does not end), and when the service goes. One's own password needs no
lock, but the old one. The settings have one window: a second start
(`--pane=users`) only tells the first which pane, by a socket in the user's
runtime folder. The shell brings it to the front, since an application cannot do
that by itself.

**A login asks PAM,** whose files are in `/usr/lib/pam.d`. `pam_unix` checks the
password, for both kinds of account, and `pam_systemd` gives a session in logind
and the user's own systemd. The second is optional, so root can log in to repair
a system without logind. A program without a file there lets nobody in. PAM and
what systemd has for both are 2.1 MB in the image.

**An image for people has no account** (`scripts/build.sh image --for-people`).
The login window asks for the first one then, a name and a password, and it is an
administrator's. `jinx-login` makes it only for the login window and only while
nobody can log in, and looks at both where nothing else is done, so that there is
no second first one. Root has no password there. Every other image has the account
`jinx` with that as its password, and root's is the same: for developing, and for
the checks that boot one. What else a setup assistant asks is #84.

**Everyone has a desktop of their own,** made of units of the system whose
instance is the user's number: `jinx-session@` is the login that logind knows, on
a console of its own, `jinx-compositor@` and `jinx-shell@` need it, and end with
it. Several are there at a time, and seatd gives the screen to the one whose
console is in front. Only the compositor's unit is in seatd's group, and only the
shell's in the one that restarts and shuts down. No account is in either, or any
program of theirs could read the keyboard.

**`jinx-login` decides who is at the screen** (`io.jinx.Login` on the system's
bus). It asks `jinx-check-password` whether a password is right, one at a time by
however many connections it comes, and starts and ends the units above. The
login window is a desktop as well, of the account `jinx-login-window`, which is
nobody's: the same compositor, and the shell with `--login`. Only that account may
log someone in, only root may open a desktop without a password, and each user may
lock, unlock, end and leave only their own. A desktop that fails gives way to the
login window.

**Logging out is a question to each application,** which may say no by staying open:
after a minute nothing was ended, and it is said by whom. So it is for a restart.

**The lock screen is a process of its own,** `jinx-lock@<user>.service`, over the
protocol `ext-session-lock`, which the compositor shows to that unit alone. While it
is locked the whole desktop is out of the scene, and no key, press or gesture reaches
it. What is said to be locked is so: the word comes once each screen has drawn a
picture without the desktop. If the lock screen ends without unlocking, the screen
stays black and locked until the unit is there again; and if the compositor does, a
note beside its socket has the next one begin locked. Only who the login service says
gave the right password unlocks: the lock screen itself, or logind's word for who
came back by the login window.

After some minutes without input the compositor dims the screen, and then asks the
shell to lock it; the minutes are settings of the shell's. What keeps the computer
awake, such as a film, keeps it from both. Before the computer sleeps it is locked:
`jinx-login` holds up each sleep for that, whoever asked for it, a closed lid among
them.

**Switching users** locks first and then shows the login window. The desktop stays as
it was on its console, and its user's password brings it back unlocked.

**The user has a systemd of their own,** which has the session's bus and its
services, so a call on that bus starts one as well. A login starts it, and the
last one to end stops it. Units and the bus's files come from the system alone. What
a program leaves in the user's folder starts nothing, and takes no service's place.

The shell, the compositor, the file picker and each application stay units of the
system. The compositor knows the shell by its control group, and in the user's
systemd any program of theirs could start a unit by that name; and the system can
confine an application where the user's systemd cannot.

**Only the shell learns what others do.** The menus of the active application
reach the shell through the compositor, by `jinx-desktop-v1`, and the shell says
back which menu opens, what is chosen and when all are closed. An application
has no business with that, so a client does not find that protocol, nor the one
for surfaces that are not windows, unless systemd started its process as
`jinx-shell@<user>.service`: the compositor looks up the control group of the process
at the other end of the socket. A name or a path would not do, as anyone can
start a program with either, and everything of a user's runs as the same user. An
application that the shell starts must therefore get a unit of its own.

**The shell's surfaces are `wlr-layer-shell`.** A wallpaper, a bar and a dock are
not windows: they are on a layer under or over the windows and held to the edges
of a screen. The protocol for that is the one other Linux desktops have, which
wlroots serves and Platform speaks (`WaylandLayer`), so JinX has none of its
own. The compositor lays them out and keeps the windows clear of a bar.

**A scale is a number of quarters,** 1 to 4 pixels to a unit. A client is told of
it by `fractional-scale` and draws that many pixels, and the compositor shows
them pixel for pixel: a window that starts between two pixels is not drawn out to
fill the one more that its place then has, which would blur all of its text.
What the compositor draws itself, corners, glass, cursors and a window on its way
to the dock, is of whole pixels at each of these scales. Which scale a screen
starts with is 1 or 2, by how small its pixels are; another is chosen with
`--scale` until there are settings for it (#44).

**The shell is one process of small parts.** `jinx-shell` starts with the
session, and systemd starts it again when it dies, with no harm to windows. What
it shows is in packages that know of no screen and are tested without one, as
`src/Wallpaper`, `src/Desktop`, `src/TopBar` and `src/Dock` are. It has one connection to the compositor for
its windows, which is Platform's, and one for the menus, which speaks our own
protocol (`src/Wire`).

**The shell draws the icons on the desktop, not Files.** It is always there, and
Files is not to run for a desktop to be seen. What is done with files is the
library that Files does it by (`src/FileWork`), so both use the same Trash. They
have one list of what was done, in a file of the user's
(`~/.local/state/jinx/undo`): Command-Z takes back the last thing, in whichever
window or on the desktop it was done, as on a Mac. The list ends with the computer's
run, and what was deleted for good leaves it. What takes longer than a second is in
a window that says how far it is (`src/WorkProgress`), the same in both; the
desktop's comes in front without taking the keyboard, and is no application in the
dock or for Command-Tab. Where two have one name on the desktop, both stay: it does
not ask yet. What neither the shell nor a menu can do, Files is opened for. The icons
are in a window of their own over the wallpaper, in the same layer, since the
wallpaper is drawn anew as the day goes. Each has a place in a grid that is
counted from the right corner at the top and kept in the shell's state; the files
are those of the Desktop folder, on the first display.

**The bar shows the active application's menus, and only passes on what is done
with them.** It says which menu is about to be shown, so that the application
can fill it in, and what was chosen; a tick moves when the application says so.
An application is called what its bundle says, by the desktop and by itself, and
without a bundle by the last part of its id.
The bar is 28 pixels high and grows down over the screen while a menu is open,
so that a press beside the menu closes it and reaches no window. What the
system's menu cannot do yet is disabled in it. Its menus have the look of Den's:
glass, dark or light with the system, which lets more through where what is
behind is blurred.

**The system's menu asks, and others do.** The shell is not root, and none of this
takes a password: restarting, shutting down and sleeping are each a socket on which systemd
starts `systemctl` (`jinx-power@`). Every window is asked to close first, so
that nothing unsaved is lost; one that is still open after a minute calls it
off, by name, and the user can go on anyway. Force Quit, by Command-Option-Escape
too, has the compositor end the processes behind an application's windows, for
an application's id is only what it says of itself. Sleep is offered only where
the firmware can: a virtual machine that slept otherwise might never wake up.
The App Store, Lock Screen and Log Out are disabled until they exist.

**Every application has a menu under its name and Help, and makes neither.** The
shell puts About, Hide, Hide Others, Show All and Quit in the first, and what it
does is the compositor's: a hidden application has all its windows off the
screen, minimized or not, until one is activated or all are shown. Quit asks each
of its windows to close. Command-H, Option-Command-H and Command-Q do the same
where no menu of the application's has them. Help has a field that finds what the
application's menus have, by words of an entry or of the menus it is in; an
application's own Help menu, where its last one is called that, gets the field.
While it is open the application is told that all its menus are about to be
shown, so that what it only fills in then is found as well.

**So it has a Window menu.** It minimizes, zooms, centers and fits the active
window, and lists the application's windows; the compositor does each, as it
does for the keys. What an application has in a Window menu of its own is shown
in the middle of it. A window has one size that fills its screen, so there is
Zoom and no Fill beside it.

An entry that says it belongs to the application, as its settings do, is shown
in the menu under its name, after About, whichever menu it was written in.

**An application's status item is beside the clock, whatever is active.** It is
an icon, a short text or both, and a menu, over `jinx_status_manager_v1`; the
application needs no window for it, and it goes when the application does. The
icon is one path in a square of 24 with no color of its own: the bar draws it in
the color of its text, so that it fits a light and a dark one. An application has
eight at most, the newest leftmost. It asks through Platform, which has the same
call for a Mac's status items.

**What no icon can say, the application draws.** A graph of the processor's load
or a battery of its own is a surface in place of the icon and the text, as wide
as it is, no higher than the bar and 400 units at most. The bar leaves room for
it and the compositor puts it there, on every display, so no picture passes
through the shell. The bar says how high it is and what color its text has,
again whenever that changes. Presses stay the bar's: it opens the item's menu,
or, where there is none, tells the application, which may show one of its
windows as the item's panel. An item may have both, as one that is all there is
to an application should, for its settings and Quit: a press shows the panel,
and one with the second button, or with Control held, opens the menu. The
compositor hangs the panel under the item, without a title bar, and asks it to
close with a press beside it; it is in no list of windows. Status items are the
only place in the bar an application can draw in.

**The meters are an application, not a part of the bar.** `src/Meters` shows the
processor, the memory, the network, disks, sensors and the battery as status
items it draws, each with a panel, and has nothing the desktop would not give
another application. What it reads is `src/Readings`, which Activity Monitor
uses too: it parses the kernel's text files and depends on no user interface,
and its tests give it recorded ones. Only what an item or an open panel shows is
read, beside the frame loop; what the machine does not have has no item.

**Activity Monitor groups by control group.** Each application is a unit of its
own (`jinx-open@…`), so everything a program starts is under it, and quitting it
asks all of that to end: SIGTERM first, SIGKILL when it is forced. A process is
known by its number and when it was started, so that a signal never reaches
another that was given the number since. The energy column is a model, not a
measurement: the share of the processor, and what is read and written of the
disk. What each process sends over the network is not shown, since Linux does not
count it, and counting it takes more rights than an application has.

**The SDK is one package and one import,** `jinx`, in `src/JinX`. An application
writes `import JinX`, and Anbu and Platform come with it, at the commits the
system has, with what compiles its views. Our own applications have nothing
another developer's would not. It stays in this repository, since it changes together with the bar
and the shell, and Sable takes one package out of a repository by its address.
Its version is `0.x` until the first release: what it hands out may change, but
not unseen.

**There is one look, in `src/Theme`.** The colors, buttons, menus, dialogs and
glass are three style sheets there, which the shell loads for the bar and the
dock and the SDK for every application, each with its own small sheet after them.
A color is written in one place, and a new look reaches every program by one
file, the shared library of that package.

**What applications share is in it:** a File and an Edit menu
that are the same everywhere, commands that run by menu and by shortcut alike,
light and dark with the desktop, one window for the settings, of the same size and
with its pages on the left in every application as in System Settings, what was
chosen there, and one document in a window, which is saved whole and asked about before
it is lost. An application is what it puts in the window and the commands it
adds.

**Files are chosen in a window of the system's,** for whatever asks the desktop
portal (`org.freedesktop.portal.FileChooser`), as Platform does. The portal has
one name on the bus, so `jinx-settings`, which holds it, takes the question, and
passes it to a socket, `/run/jinx/pick`, of which systemd starts one
`jinx-picker` for each. The window is thus a program of its own, which can read
the user's folders where the application that asks may not, and none of it runs
in `jinx-settings`. The answer goes to who asked and no one else, only they can
take the question back, and it is taken back as they leave the bus. What is known
of folders without a window is `src/Folders`, for a file manager to use as well.
It shows folders beside each other, or one as a list. A closed-in application sees
the files that were chosen there and no others: its gate reads the answer, and shows
it those before it hears of them.

**A program that is not ours has the same dialog.** It asks the same portal, and GTK's
and Firefox are told to do so by `GTK_USE_PORTAL` and `GDK_DEBUG=portals`, which
`src/Sandbox` sets, and the shell's profile for what is started in a terminal. One that is
closed in is given a name on the bus by its gate, as GTK's end without; it has that
for itself, and the bus does not hear of it. Programs of GTK also speak to a service by
its connection's number: the gate knows whose that is, and judges them by the name.

**The logo is a black cat, one eye open and the other an X:** the unlucky one,
winking. It is one path in one color (`src/TopBar/src/Logo.svg`), that of the
text it stands with, and is where the system's menu opens.

**The start shows the logo and a bar, not messages.** The logo is the kernel's
own boot logo, so it is there before any program runs. The bar under it is
`jinx-splash` (`src/Splash`), which draws on the framebuffer what systemd says of
its progress until the compositor has the screen. The messages go to the serial
console, and the rescue entry has them on the screen.

**The desktop is dark until the user says otherwise.** `jinx-settings` answers
on the session's D-Bus by the desktop portal's own interface
(`org.freedesktop.portal.Settings`), so whatever knows how to ask a Linux desktop
follows it, and hears of a change: Platform does for our applications, and
JinX has no protocol of its own for it. It is one of the settings below, which the
portal only tells of: `jinx-settings write io.jinx.Desktop appearance light`
changes it.

**Settings are declared, typed, and in one place**
([#34](https://github.com/Rikarin/JinX/issues/34)). `jinx-settings` keeps them for
the user's session in a SQLite database, through the database clients of Sable
([Clients](https://github.com/SableLang/Clients)), and answers by `io.jinx.Settings`
on the session's D-Bus. A setting belongs to an application by its identifier, or to
the desktop as `io.jinx.Desktop`. What it is comes from three layers, each over the
one before:

1. the standard one, which the application declares with the kind, what it may be,
   and a line for people;
2. what an administrator set for everyone, `/data/settings/everyone.json`, which
   only root can write;
3. what the user chose.

Only what was declared can be set, and only to what it may be, so an application
finds nothing that it did not foresee; a value of a former version that no longer
fits counts as none. An administrator's is a default, not a rule: the user goes over
it. A change is told to every program that watches, with the same value for all.
Applications have it through the SDK (`app.preferences.setting`), and people through
`jinx-settings list`, `read`, `write` and `reset`, as `defaults` is on macOS. Any
program of the user's can read and write them all, as with a user's files: secrets
do not belong here. An application that is closed in reads and writes its own, and
reads the desktop's.

How the user arranged the desktop is there as well, as `io.jinx.Shell`: the
wallpaper, the applications in the dock, the order of the menu bar's status items,
and by what the desktop's icons are sorted. It is a domain of its own, which no
application that is closed in can read, since the dock says what the user has
installed. The shell follows it, so `jinx-settings write io.jinx.Shell wallpaper
harbor` is seen at once, and an administrator can give everyone a dock to begin
with. What only came about is no setting and stays in the shell's state directory:
what was opened last, and where each icon of the desktop lies. The folders in the
dock are a list that Files adds to (`FolderList`), and Files may not change what is
the shell's.

**A screen has a number of pixels to a unit,** a whole one. Places and sizes are
in units, and what is drawn has all the pixels: text, corners, blur, shadows and
cursors. A screen as fine as a Mac's, 192 to an inch or more, is at 2. The
compositor draws the pointer, the text cursor and the arrows itself, since those
that wlroots brings have one size.

An application that does not answer within two seconds, after something was done
with it (`xdg_wm_base.ping`), has the pointer turn into a disc of colored sails
that spin, for as long as the pointer is over its windows. It is the compositor
that finds out and draws it, since an application that hangs cannot. One that
knows it is busy may ask for the same (`wait`, `progress`).

**The dock has what is kept in it, what runs, and what is minimized.** The
compositor tells the shell of every window over `jinx_desktop_v1`, and the shell
says which is to come to the front or to close. A click goes to the window of an
application that was active last, or opens the application. What is under the
pointer when the tiles swell is what was there before, so nothing moves away from
it. The dock's window is higher than the dock, for tiles that swell and for its
menu, and takes the pointer only where there is something. A minimized window
has a tile of its own behind a line.

**What is not kept in the dock is behind its line:** what runs, and the three
applications that were opened last, which stay when they have closed. Behind
another are minimized windows, folders and, always last, the Trash. Where nothing
is between the two lines there is one. What
is dragged is at the pointer, and its place closes and opens as it goes out and
comes in. Let go over the Trash it is kept no more, or is none of the three;
while it runs its tile stays. Let go anywhere else outside the dock it goes back
to where it was. One that is dragged among those that are kept is kept.

**Files is the desktop, so it cannot be quit.** Its tile is always the first in the
dock and says that it runs. It can be neither moved nor taken out, Command-Q does nothing in it, and there
is no Quit in its menus. No process waits for that: a window of it is a program
that ends with it, and the shell and the compositor stand for the rest. Its menu
in the dock has what works without a window too. It has the folders the user was
in last from a list (`RecentFolders`) that Files writes and the shell reads.

**How the dock is, is a setting of the desktop:** at the bottom, the left or the
right, how large its tiles are, how large the one under the pointer gets and whether
it grows at all, and whether the dock hides. They are `dock.*` of `io.jinx.Desktop`,
the page Desktop & Dock of System Settings and the menu of a press beside the tiles
change them, and the shell follows them while it runs. Where there are more tiles
than the edge has room for, all are smaller. One that hides keeps no room from the
windows, and comes as the pointer touches its edge.

**An application says on its tile what it has to say** by `App.dock`: a badge, how
far it is with something, and entries in the tile's menu. The shell answers for that
at `io.jinx.Dock` on the session's bus. What was said is gone with the connection that
said it, an entry that is chosen is told to that one alone, and the gate lets an
application speak for its own tile and no other.

**Notifications are the freedesktop service,** which every program knows, and the
shell answers for it on the session's bus (`src/Notices`). One comes in the upper
right corner (`src/NoticeCenter`), goes after a few seconds, and is then behind the
clock with all others, those of an application together. It can have actions, a
reply and a picture; what was chosen is told to the connection that sent it and to
no other. What is kept is in `~/.local/state/jinx/notifications`, for the user alone:
50 of an application and 300 of all. One that no program hears any more opens its
application.

**The gate says who sent a notification,** whatever that says itself, and takes out
what would have the shell open a file. It is urgent, and then seen though nothing is
to disturb, only where the application declared `system.notifications.critical`. An
application that did not come with the system is asked about when it sends its first,
which waits for the answer. A program that somebody runs in a terminal has the user's
rights and calls itself what it likes. Who may, how each is shown (a banner, an alert
that stays, or in the center alone) and Do Not Disturb with its hours are settings of
the domain `io.jinx.Notifications`. What the user says of Do Not Disturb holds until
the schedule turns it the next time.

**The control center has what this machine has, and no more** (`src/ControlCenter`).
A tile changes the real thing and shows what that says of itself, so what is changed
elsewhere is seen there; before a service is there, its tile is not either. Now these
are Do Not Disturb, the dark look, whether the dock hides, and what plays: each program on the session's bus
that speaks MPRIS, as players on Linux do. Of such a program's picture only a file is
read, and nothing is fetched for it. The sound has a slider and its outputs there, and Wi-Fi
its networks, of which one with a password is joined in System Settings; Bluetooth has the
devices that are paired there. Sharing between devices comes with
[#115](https://github.com/Rikarin/JinX/issues/115). An application that is closed in
cannot say that it plays something: its gate lets it take no name.

**Sound is PipeWire's,** with WirePlumber to say what is played where
([#43](https://github.com/Rikarin/JinX/issues/43)). Both are upstream's, in C, with the
GLib and Lua that they need. No account is in the group of the sound cards, so that no
program of the user's has a card to itself: units of the system start the two as the
user who is logged in, with that group, as the compositor has the screen. They go with
the desktop.

Platform plays and records by ALSA, and PipeWire's plugin for it is the default device
here. So Platform needs nothing of PipeWire's: an application is asked for no more than
on another Linux, and what was written for ALSA works as it is. A program that knows
PulseAudio is answered by PipeWire as well.

`jinx-sound` (`src/Sound`), a service of the session, says what there is to play on and
how loud it is, in the contract `io.jinx.Sound`, for the shell and for System Settings.
It asks PipeWire by its own tools, and keeps nothing: which device was chosen and how
loud it was WirePlumber remembers. A device is called as the way out that is in use, so
that headphones are "Headphones" once they are plugged in. The system's own sounds are
made from a few notes as they are played; no recording is in the image. An application
may have them played and nothing else of it.

The keys for it the compositor takes, before any window, and tells the shell. A press is
a sixteenth, and with Shift and Option a quarter of that, as on a Mac. Where there is
nothing to hear, the keys do nothing and the tile is not there.

**A closed-in application plays, and hears nothing that it was not given.** PipeWire
has a socket for those that may only play and one for those that declared
`devices.microphone`, and the gate shows an application the one or the other. By which
it came PipeWire itself writes down, and a script of ours
(`base/recipes/wireplumber/jinx-access.lua`) gives each the devices that it is for. It
sees no other program, and so can neither listen to what one plays nor change it;
what it makes other than a stream is taken away. Nobody is asked yet, as each time at
the first use ([#46](https://github.com/Rikarin/JinX/issues/46)).

**The network is systemd-networkd's, with iwd for Wi-Fi, resolved for names and
nftables for the firewall** ([#41](https://github.com/Rikarin/JinX/issues/41)). Each is
upstream's. A cable works with nothing set up, and goes before Wi-Fi. Roaming between
the stations of one network is iwd's. No name server is built in: where the network
gives none, there is none, and nobody is asked that the user did not choose.

`jinx-network` (`src/Network`), a service of the system, tells them what the user wants
in the contract `io.jinx.Network`, and keeps only what none of them does: the name
servers and proxies that were set, the private networks and whether the firewall is on.
Before networkd starts, `jinx-network prepare` writes those where networkd reads them,
since `/etc` is not written. Whoever is logged in joins and leaves networks; the
firewall, the name servers, the proxies and the private networks are of everyone who
uses the computer, so an administrator says yes to them.

A private network is WireGuard's, added as the configuration that its owner hands out.
What that would have run as a command is refused and not left out, since the network may
not be safe without it. Only root and networkd read the keys.

The firewall lets in answers, what the local network needs to work, and nothing else.
It is loaded before there is a network, and does not know of applications yet.

An application asks for its proxy at the desktop portal, as on other Linux desktops. One
that is closed in gets it where it declared the network. What reads only the
environment of its process is not told of a proxy.

**Bluetooth is BlueZ's** ([#42](https://github.com/Rikarin/JinX/issues/42)). It runs where
there is a radio, hands keyboards and pointers to the kernel, and keeps the devices and
their keys. `jinx-bluetooth` (`src/Bluetooth`), a service of the system, has it do what the
user wants, in the contract `io.jinx.Bluetooth`, and keeps only whether the radio is to be
off. Whoever is at the computer pairs, connects and forgets devices, as with Wi-Fi.

It is BlueZ's only agent: who that is says yes for the user as something is paired, so the
bus lets no program of a user be it. The computer is seen by others, and answers one that
wants to be paired, only while someone looks for devices, which ends with the connection of
whoever asked for it. What is paired connects by itself, also at the login window. A
keyboard or a pointer that was disconnected would be back at once, and so stays away until
it is wanted or the service starts anew.

Headphones and speakers are devices of PipeWire's like others, called as they call
themselves, and WirePlumber changes them between music and calls. They play by SBC, which
all of them have; the other codecs are a library each. The computer is no speaker for a
phone. An application that is closed in is told of none of this.

**The local network is Avahi's** ([#149](https://github.com/Rikarin/JinX/issues/149)).
It alone speaks mDNS: CUPS needs it, and where two do, each answers for the same name, so
resolved, which finds all other names, has that turned off. Every program finds `printer.local` by `nss-mdns`, one
that is closed in included, as it finds any other name; whoever speaks mDNS past Avahi is
refused by the firewall.

`jinx-nearby` (`src/Nearby`), a service of the system, is the only one that applications
ask, in the contract `io.jinx.Nearby`, so that Avahi can be replaced. It says who offers
something of a kind, in a list that is asked for again once it has changed, and announces
what an application offers for as long as that is on the bus. Before, it looks that it is
the caller's own program that listens at that port, and only then are others on the local
network let in there, until it ends.

As on a Mac the computer's name is announced from the start, as `<name>.local`, and
nothing else is unless an application offers it; both are changed in Settings, below
Sharing, by an administrator. Where another computer has the name, this one goes by
`<name>-2.local`, and the user is told once. Nothing that is turned off here hides the computer
from its router, which networkd tells the host name as it asks for an address.

An application declares `network.local`, and is asked about the first time that it looks
or announces. The shell asks, by the name that the gate knows and not what the application
says; what the user said is in the settings (`io.jinx.Permissions`) for the other questions
of this kind to come. Who runs without a gate, as from a terminal, is not asked about, as
there is nobody then to say who they are.

**Disks are mounted below `/Volumes`, by one service**
([#53](https://github.com/Rikarin/JinX/issues/53)). `jinx-disks` (`src/Disks`) reads what
there is of what udev found, and tells it in the contract `io.jinx.Disks`; udisks would be
a library and a daemon for what are a few files and five calls of the kernel. A stick is
there as it is put in, for who is at the screen, and not before they are logged in and the
screen is unlocked: nobody has the kernel read a disk by putting it into a computer that
is left alone. Another system's disk inside the computer is an administrator's to use, and
the system's own are not offered at all.

FAT, exFAT, ext4 and Btrfs are read and written, and NTFS is only read. What has no owners
is all the user's who it was mounted for, and no others see it; nothing on a volume is a
device or runs as somebody else. Ejecting lets go of all that is on the drive, and is
refused with the name of the program that still has a file open. One that is pulled out is
let go of, too late for what was not written yet.

A name on a stick is anybody's, so it never leads out of `/Volumes`, and each option goes
to the kernel by itself: a comma in a password is a letter of it. A folder that another
computer shares is mounted by the kernel's SMB, 2.1 and later; SMB 1 is not compiled in.

An application's image is copied to where only root writes, and is looked at and mounted
there, since whoever gave it could change theirs in between. On Btrfs that copy takes no
time and no room. It is opened by who asks, who hands over the open file, so that the
service reads nothing for somebody who could not. Images of others, such as `.iso`, are
not mounted: the kernel would read what nobody vouches for.

**Installing is a service as well.** What is dropped on Applications goes to
`jinx-installer` (`src/Installer`), which copies it to beside where it is to be, verifies
the copy and asks for an administrator, by the name that was signed. Then it takes the
place of an older one of the same in one step. Another application of that name is not
replaced. An application of the system that sees all files may ask for either service, and
no other may; erasing a disk is not among what it may ask for.

**Printing is CUPS' without a driver, and the dialog is the system's**
([#45](https://github.com/Rikarin/JinX/issues/45)). Every printer that speaks IPP
Everywhere or AirPrint is found by itself and needs nothing installed. One that needs its
maker's driver is shown as such and cannot be chosen: a driver is a program of somebody's
that runs as the system, and CUPS gives them up too. There are no queues to set up, so
nobody may change CUPS, administrators included. It starts as something is printed. It
goes by who the kernel says is asking and not by what they say, and tells nobody what
others print. Of the filters there are the two that a PDF file needs.

`jinx-printing` (`src/Printing`) is the user's, and the only one that asks CUPS, in the
contract `io.jinx.Printing`.

Neither Platform nor Anbu has the print dialog, which the issue left open. A dialog of the
application's would need the printers and the right to print, and could print without one.
So an application asks the desktop portal (`org.freedesktop.portal.Print`), as it does for
a file to open, and `jinx-print-panel` (`src/PrintPanel`) asks the user. What the
application learns is the size of the paper. It then hands over a PDF file, once for
each answer, and the system prints it or saves it where the user said: that file is the
user's, and the application is not told of it. This open file is the only one that the
gate lets through.

The SDK has `app.print`, for a text or for pages that the application makes itself. A text
is laid out by `jinx-print-pages` (`src/PrintPages`), a program of its own that the
application starts, as closed in as itself. It is not in the SDK, since the PDF library
names another Anbu than ours, and no program can have two
([Sable#6851](https://github.com/Rikarin/Sable/issues/6851)).

**Scanning needs no driver either.** What prints without one and has a glass mostly speaks
eSCL too, which is HTTP and XML, and `src/Scanner` speaks it itself. So there is no SANE,
whose drivers run in whoever scans, and no service: an application with the right to the
local network is enough, closed in like all others. It finds scanners by `app.nearby`.
What it got is kept as it came, as a picture or in a PDF file. A scanner without eSCL, one
at a cable and one that only answers by TLS are not found.

**Displays, keyboards and pointers are the compositor's, and the shell says how they are
to be** ([#44](https://github.com/Rikarin/JinX/issues/44)). What the user wants of
keyboards, pointers, the night light and sleep is in the settings like the rest, and is
so at once. How displays are arranged the compositor keeps itself, since it needs that
before there is a shell: once for each set of displays, known by what they say of
themselves. Another arrangement is asked about, and is as before after fifteen seconds
in which nobody says yes, as the user may see nothing of it. Windows go along with their display.

System Settings asks the shell, by the contract `io.jinx.Devices` on the session's bus
(`src/DeviceLink`), and no other application gets past the gate with that. How bright a
display or the keys are logind sets, for who is at the screen. The layouts are
xkeyboard-config's; Control and Space go to the next. The login window is typed in by
those of whoever had the last desktop, so that a password is the same keys everywhere.

logind has a computer sleep as its lid is closed, and not while another display is
connected: then the lid's display goes off, and its windows go to the other. One that
nobody uses sleeps after the time that was set, unless a program holds it awake; on
mains that is never, until the user wants it. It is locked first.

To save power is the firmware's business where it has a word for that, and else the
processor's. Both are files that root writes, so `jinx-power-mode` (`src/PowerMode`)
does no more than that. The shell says when: never, on the battery, or always.

Not here yet: a window for a network that wants one to log in (it is said that it does,
and there is no browser), companies' Wi-Fi (802.1X), and proxies by a script.

**Pictures of the screen are the shell's to take,** and nobody else's. The keys are
the Mac's: Shift-Command-3 for all of it, 4 for a box or, with Space, a window, 5 for
a bar to choose in, and Control with them to copy. The compositor draws the picture
anew, without what the shell shows for it, and hands it over by our own protocol, which
only the shell's connection has; the protocols by which any program could take one
(`wlr-screencopy` and its like) are there only for tests. None is taken while the
screen is locked. It is a file on the desktop, or where the user says in the bar, and
is in the corner for a while (`src/CapturePanel`).

**Another program asks at the portal** (`org.freedesktop.portal.Screenshot`), and the
user is asked each time, before anything is taken; Escape is a no. Who asks
is not what it says: the gate writes in the identifier of the application behind it,
which the portal takes from the gate's program alone, and of any other it names the
program that the kernel says it is. The shell answers the portal and nobody else, and
of the pictures in `~/.cache/jinx/captures` an application sees the one it was given.
A program that somebody runs in a terminal has the user's rights and reads their files;
the screen it does not get without the question.

Recording waits for something that encodes video.

**Files are let go over the dock:** an application that opens them opens them, a
folder takes them as Files would, and the Trash throws them away. What would take
them is lit. The desktop's own icons are dragged within the shell, which knows at
once what they are. Of what another program drags the files are known only as they
are let go; until then every application that opens anything is lit.

**Folders are in the dock beside the Trash,** where they stay as windows come and
go; Downloads is there until the user takes it out, and the shell makes it. A click
has what is in one come up out of its tile, in a bow as on a Mac: the eight that
came last, the newest the lowest, and on top a round arrow, which opens the
folder in Files. The second button opens it in Files too. Files
adds them to a list of the user's (`FolderList`), which the shell reads and
changes as one is moved or taken out. The favorites
at the side of Files and of the Open panel are such a list too. A folder that is
renamed or moved in Files stays in both.

**What is dragged in Files is seen,** by the picture and the name of the first and
a number for more. Over what cannot take it, itself, a folder that the user may
not write to, or no folder at all, the pointer has a no-entry sign (drawn by the
compositor, for every application that asks for `not-allowed`). A folder it is
held over opens after 0.8 seconds, at the side too, and where the files are then
not dropped the one they are in is shown again. Between two favorites a folder
becomes one.

**A window that is not the active one is gray where it was blue.** The SDK marks
its page (`App.markActive`), and the theme's colors follow from that, so no
application does it itself.

**A minimized window is seen to go into its tile,** and to come out of it. The
compositor draws that, from a picture of the window it takes as it starts, so it
is the same for every application and none has a part in it. The shell says
where the tiles are (`set_tile`); until it has, windows go to the middle of the
lower edge.

**A zoomed window is a window like any other:** it keeps its round corners and
its shadow, and can be dragged and resized. Either ends the zoom, and leaves the
window the size it had. Pressing its bar alone does not, so a double click brings
it back.

**A window fits its screen, a side or a quarter of it,** by being dragged to an
edge or a corner of the screen, where it is shown first what it would take, or
by the arrows with Control and Option: to a side, from there up or down to a
quarter, up to all there is and down to where it was. The green button, or
Control-Command-F, gives it the whole screen, in a space of its own beside the
desktop it was on; the bar and the dock come as the pointer is at the edge. With
Option the green button zooms.

**Each screen has desktops beside each other,** at least one, and the windows that
have the whole screen in their own places between them. Control and an arrow go to
the next, and so do three fingers on a trackpad: what is seen goes as far as they
do, and where they let go it goes on to what is nearer, or where it was thrown. It
can be taken hold of again on the way, and no press waits for it. The wallpaper,
the bar and the dock stay where they are. What two fingers do, pinching for one,
is for the application. Which desktops there were is not kept over a restart.

**The overview shows all windows of a desktop beside each other,** by Control-Up
or three fingers up, and its screen's desktops in a row above them. There a
desktop is added, taken away, whose windows go to the one beside it, and put
elsewhere in the row; and a window is dragged to one. The compositor draws it
from what the applications draw at the moment, so that they need not know of it,
and where all is follows from the windows alone: the same ones are always in the
same places. The shell only writes the names and signs on it, and takes no press.

**Command-Tab goes from one application to another,** with all its windows, and
Command-` from one of its windows to the next. The compositor sees to both, so
neither needs the shell or an application to answer; the shell shows what there
is to go to, for as long as Command is held down.

**A window goes back to where it was,** and to the size it had, after its
application or the compositor was started again, or its screen was unplugged and
is back. Each arrangement of screens has places of its own. The compositor keeps
them, by application and title, of the title only a hash.

**A window is resized from 5 units on either side of its edges,** since nobody
hits less, whatever it sees to itself; one of a fixed size from neither. The compositor draws the arrows for that, also for a
window that sees to its own edges: an application says which cursor it wants
(`wp_cursor_shape_v1`), and has no theme of its own.

**An application is a folder,** `<Name>.app`, installed by copying it and removed
by deleting it: `Contents/Info.json` says what it is, `Contents/Bin` has its
program, `Contents/Resources` what it reads, and `Contents/_Signature` the list of its
files and its signature. `src/Bundle` reads, signs and verifies one, and
`jinx-bundle` (`src/BundleTool`) makes one of a Sable package. The system's own are in
`/usr/lib/jinx/applications`, which nothing can change; `/Applications`, on
`/data`, has what was installed for everybody, and `~/Applications` the user's.
They are looked at in that order, and the first with an identifier is the one, so
that none can replace the system's. How one is signed, and the image it is handed on in,
`<Name>.jdi`, are in [app-bundles.md](app-bundles.md).

**Which there are is no list that could be wrong**
([#38](https://github.com/Rikarin/JinX/issues/38)). `Registry` (`src/Bundle`) reads
the folders once and is then told by the kernel what changes in them, so that an
application copied in, replaced or deleted is in the dock, the menus and the icons of
files, or gone from them, at once; no other is read again. What the user kept in the dock
of one that is gone is there again with it.

**A file opens in what the user chose for its kind,** the end of its name, and else
in the first that knows it: the system's before others. Get Info has the choice, "Open
With" the chosen one on top and with "Other…" any that is installed, whether it says
that it opens such files or not, and `open`, Files, the desktop and the dock all go by
`~/.config/jinx/default-applications`. It holds for all files of a kind; for a single one, as
a Mac can, it cannot be said.

**Recent documents are written down by the gate, not by the application,** in
`~/.local/state/jinx/recent-documents`: what the user opened with it or chose in the
dialog. "Open Recent" of the SDK's File menu asks the gate (`io.jinx.Documents`), which
answers about this application alone and shows it one of them again. It is refused
where the path leads elsewhere by now, since the application could have put a link there.

**What the user chose can be kept, and is taken back in System Settings.** An
application sees a chosen file until it is quit, unless it asks to keep it
(`KeptFiles.keep` of the SDK): then it is there at each start, a folder with all that
is in it. The gate writes that down, in `~/.local/state/jinx/kept-files` with a list
for each application, and keeps only what the application sees by the user's choice.
It is not shown again where its path leads elsewhere by now. Privacy & Security lists
them all, which only the gate of System Settings answers, and what is taken back there
is gone for its application once that is quit.

**Nothing starts that is not signed by somebody trusted.** `open` verifies an
application each time, asks the user once about what did not come with the system,
and says what is wrong and what can be done. An administrator adds to who is
trusted, and takes it back. The image's own applications are signed as it is built,
by an authority of that image alone whose keys are forgotten right after, unless
`build.sh --signing` is given who signs.

**An application is opened by asking at one socket,** `/run/jinx/open`, of which
systemd starts `open --serve` for each connection, in a unit of its own, and that
starts the application if it is in one of those folders. So each has a control
group of its own, none can pass for the shell, and the shell needs no right to
start anything. `open` in a terminal and the dock do the same. The socket is one for
everyone: a small program, `jinx-as-caller` (`src/AsCaller`), has the kernel say who
connected, becomes them for good, and only then starts what the unit is for. The
file picker's socket is the same.

**An application is closed in, and nothing of that is root**
([#57](https://github.com/Rikarin/JinX/issues/57)). `open` starts it by two small
programs of ours, which have the user's rights and no others:

- `jinx-confine` (`src/Sandbox`) gives it namespaces of its own, in which it is the
  same user. It sees `/usr` and a few files of `/etc`, read only; its own folder,
  `~/Library/Containers/<identifier>`, which is its `HOME`; five harmless devices; the
  compositor's socket and its gate's. It sees no other process, has no network, no
  capability, and cannot get any. A filter refuses the calls into the kernel that
  lead to other views or other programs, or that no application needs. A process
  outside keeps all this, and ends it by ending.
- `jinx-gate` (`src/Gate`) is what it finds where the session's D-Bus is. Every
  message is read, judged and written anew. It may ask for its own settings, for how
  the desktop looks and for a file; systemd, which would start anything, is not
  there. No open file goes through it, either way, but one that is to be printed: what the user chose is shown to the
  application as below, and not handed to it. Each application has a gate of its own, since on one bus for all of them
  nothing would tell one from another: all are the same user.

A file that the user opens with it or chooses in the dialog is shown to it at the
path that it has, by a mount from outside, for as long as it runs. It sees that
file and not the folder, so saving writes over it instead of putting a new one in its
place; the SDK does. When another program puts a new one there, it is shown that.
A link is followed only where the application could not have made it.

A file that is pasted into it is shown in the same way, before it has its name
(`jinx_files_v1`): the compositor tells its gate, and waits. Only one that the program
it was copied in could see itself, which the compositor looks up in the view of that
program as it is copied. Else an application could copy the name of a file that it was
never given, and paste it. A link counts as what it led to then. Nothing of this is
written down as opened. What is dropped on a window is to go the same way, once
something can be dragged from one application into another.

What it needs besides, it declares (`permissions` in [app-bundles.md](app-bundles.md)),
under its signature. Now that is `network.client` and `network.server`, which are one,
and `files.home`; the others are not given to anyone yet. What it is refused at the
gate or by the filter is in its unit's journal, once each, by name. What it does not
see is not there for it, and nothing notices that it looked.

It is `open` that closes an application in, for the dock, Files and all else that
starts one. Its program run by hand in a terminal has the user's rights, like any
other there. On a Mac the kernel goes by the signature, and does it there too.

**The system's own applications are closed in as well,** each with what it is for and
no more, by names that no other bundle may use:

- Console sees the log's files, read only.
- System Settings may change the desktop's settings, and on the system's bus, which
  has a gate too, ask for the accounts and for the password window. All others learn
  there only which JinX this is.
- Meters and Activity Monitor see no other process and none of the machine's networks.
  They ask their gate, which looks for them: a fixed list of files in `/proc` and
  `/sys`, and for Activity Monitor whose a process is, what it has open, and to end one
  of the user's (`src/Gate/src/Machine.sb`). What a process has in memory or in its
  environment is not on the list.
- Files sees all files as the user does, and may have others opened by `open`. It has
  no network, no other process, and neither the session's sockets nor systemd. It
  could still write what a shell reads as it starts, since that is the user's file.
  `/run` is not shown to it, so a disk that is mounted there is not either.
- Terminal is free, in `src/Bundle/src/Confinement.sb`: what the user runs in it has
  the user's rights.

An application has one folder that all of its starts share, in memory, where the
second finds the first (`JINX_SHARED`).

`src/Sandbox/tests` and `src/Gate/tests` have applications that try every way out we
know, for each of these rights.

**Every program that crashes leaves a report,** which systemd-coredump puts in the
journal, with what was in its memory in `/var/lib/systemd/coredump`, for root
alone: `coredumpctl` lists them. It has no stack, which would take elfutils.

**Of an application's there is a window as well:** what quit, how it ended and the
last lines it wrote, with Reopen and OK. `jinx-crash-reports` follows the journal
for that. An application is told by the file the kernel says it ran and the unit it
was opened in, so any of its windows is one, and what somebody runs in a terminal
is not. A service has no window, since systemd starts it again. Not everyone who
uses the desktop may read the journal, so that one has a user of its own, may do nothing but
read, and says at a socket that only it can open which application it was; `open`
on the other side shows the window as the desktop's user. Reopen asks at the socket
for opening, so it is verified as at any start.

**Console shows the journal to administrators.** They are in `systemd-journal`
besides `wheel`, as only an administrator reads the whole log on a Mac; anyone else
sees what their own programs wrote. So an application that an administrator opened
could read it as well. `src/Console` runs `journalctl`, which knows the journal's
format, and lists the messages since the machine started and the crashes. It
changes nothing in the journal: Clear empties the window.

**Terminal works as iTerm2 does:** tabs, a tab split into panes as often as wanted,
one of them zoomed, and what is typed going to all of them if so wished. The keys
are its too. The terminal itself is Anbu's `TerminalView`. The shell says where it
is, what it runs and where each prompt starts, by the marks other terminals know
(OSC 7, 2 and 133); `/etc/zshrc` sets them, so nothing has to be installed. A
program that still runs is not ended without a question, and the kernel says which
one is in front.

**What the system asks is in the middle of the screen,** wherever that window was
left before. These are the windows of `io.jinx.Open` and `io.jinx.Print`, which the
compositor knows by name.

**The compositor blurs what is behind glass,** where a surface asks for it by
`ext-background-effect-v1`, which any application may. It is done on the CPU, on
a quarter of the size and only in the parts that are asked for, right before the
surface is drawn; what is drawn again near glass has all of it drawn again.

**A wallpaper is an SVG file that knows the hours.** Its classes get their colors
from a style sheet, and further sheets have those of the morning, the evening and
the night, each with the time from which and until which it holds. Between two of
them the colors are mixed, so the picture changes with the day as the light
does, and it is sharp on a screen of any size. The pictures are our own. Each day
has another, until one is chosen.

**The desktop is a place of its own, and belongs to Files.** A press on the
wallpaper takes the keyboard from the window that was active, which stays where
it is, and the bar then has the menus of Files; so it does once the last window
has closed. The shell publishes those menus itself, with what needs Files
disabled, so the desktop is there whether Files runs or not; what opens a folder
starts Files with it.

**What is done to files is done by one engine,** `src/FileWork`, and Files is a
window on it. It works on a thread of its own, says how far it is, asks where
two have one name, and gives back what it did, which is what undoing goes by. A
copy has another name until it is whole, and what is replaced goes to the Trash,
so that neither a full disk nor a pull of the plug leaves half a file where a
whole one was. Between two disks a file is removed only after its copy has been
written out. The Trash is that of freedesktop.org, one for each disk, so that
other programs share it.

**What is in a file is seen without opening it.** Space opens a window with it, in
Files and on the desktop, and the arrows go from file to file; it is called Glance.
Pictures, fonts and what applications have a program for are their own icons. The
window is in who shows the files (`src/GlancePanel`), as that of the copies is.
A folder, and a file that nothing is seen of, is its icon on glass, with its name, how
much it is and when it was changed; that window is smaller, and one that grows by
itself is moved out from under the dock.
What it shows is made by `jinx-glances`, which the session's bus starts, and kept in
`~/.cache/jinx-glances` until the file changes, 256 MB of it at most.

A file from anywhere is read as soon as it is seen, so whatever reads it is taken to
be the file's from then on. Each file has a process of its own, closed in by
`jinx-confine`: it sees the system, its own bundle and that one file, to read, and
has no network, no screen and no bus. After eight seconds it is ended. What it
leaves is pixels, a text or a list of names, never a file in a format, and is read
as something that a stranger wrote. Where a program fails there is the file's icon,
and nothing else has happened. What a file is goes by what is in it, and by its name
only where that says too little.

An application brings a program for kinds of its own (`previews` in its `Info.json`),
made with `src/Glance`; Chess shows the board. The system's own goes first, but for a
file that is only a text to it. One from elsewhere is asked once the user has opened
its application, and only while that is what was signed. Of applications only one that reaches
every file may ask, which is Files: for the others it would be a way to read what
they were not shown. A PDF has its icon until there is something that draws its
pages, and so have sounds and movies.

**What the user has is found by its name at once, and by its words soon after.**
`jinx-beacon` keeps an index for each user, in SQLite's FTS5, and answers
`io.jinx.Search`; its command line is `jinx-beacon find <words>`. The names follow the
kernel's events. What is in a file is read once it was left alone for a second, and
what was there before only while the machine is on its charger and less than a third of
its processors are at work. On battery no more than twenty files a minute are read, so
what somebody saves is found, and a copy of a thousand waits. All of it has a low
priority. A name comes before a word in a file, and what the user uses before the rest;
that counts half after two weeks, and can be forgotten.

It indexes the home folder without what is hidden, `Library`, what says that it can be
made anew (`CACHEDIR.TAG`), `node_modules`, and other disks. An application is one thing,
and not its files. `excluded-folders` of the settings `io.jinx.Search` takes more out, and
what was known of them goes at once, from the disk as well; a test looks for the words in
the file's bytes. The index has words and no texts, so no file can be read from it, though
who has it knows which words the user has; it is readable by the user alone.

A plain text is read by the service, which has nothing to understand in it. A page, an
office document, a book and the names in an archive are read by a program closed in with
that one file, as Glance's are, by the same code (`FileReading` in `src/Sandbox`). Of a
PDF, a picture and a sound there is the name.

An application adds what is its own (`SearchItems` in the SDK), under its identifier and
no other: the gate looks at it. It goes with the application. To search is for
applications that reach every file, as with Glance. What is there only while it is asked
for, such as a sum, is the search window's, and not in the index.

**Command-Space opens the search window,** whatever is active, and the same keys,
Escape and a press beside it close it. The compositor has the shortcut and tells the
shell, which draws the window over all else (`src/SearchPanel`). While it is open no key
is an application's, not even one that is in its menu.

The index is asked beside the drawing, for the last that was typed and not for what was
typed meanwhile; what was found before stays until the answer is there. The best is on
top and chosen, and the rest is under it by what it is. Return opens, and Return pressed
before the answer waits for it. Command-Return shows a file in Files, and Command-Y looks
into it in the same window. Space types one, so it is not that key as it is in Files.

The window itself works out sums and conversions, by the Calculator's engine, and Return
copies what they come to. It knows the pages of System Settings (`SettingsPages` in
`src/Services`) by what is in them. An application hears in `App.foundItem` which of its
items was chosen. Without the index those three still work. There is no dictionary,
for want of one to ship, and no search of the web before there is a browser. Money is
not converted: the rates would be asked of somebody on the network.

**A document saves itself,** where its application says so
(`FileDocument.savesItself`): once nothing was changed for two seconds, in the
file it has. It does not when another program has changed that file since, or
when saving would lose something the file had; then the user is asked. Text Edit
shows an RTF file in Anbu's code editor, which has one font for all of it, so
the text and four styles are kept, and what would be lost, such as pictures, is
named above it until there is
[a rich text editor](https://github.com/SableLang/Anbu/issues/4106).

**A finger is the application's where it draws,** and the pointer where the
compositor acts: on a title bar, an edge or a control, and over an application
that knows nothing of touch.

**zsh is the shell a user gets.** root keeps bash, so that a broken zsh can be
repaired, and `/bin/sh` is dash.

**The shell needs no framework.** The prompt has the folder, the branch of git and
the number of a command that failed, and reads the branch itself rather than start
git. The machine and the user are in it only over a network or as root. Option with
an arrow goes by words, and the arrows find what began like the line. A command
there is not is answered with how to get at it here, where that is known. The list
of completions is made with the image, so that a shell starts in some 25 ms.

**The command line tools are upstream's.** None is rewritten. Where projects
compete, the one that macOS has is taken if it is also the smaller: Kernighan's
awk, libarchive's tar and mandoc's `man`. grep, sed and find are GNU's, since
that is what a script written for Linux expects. The manual is indexed as the
image is built, for the running system could not write the index.

**Platform is the way to the system.** An application does not talk Wayland or
D-Bus itself. What Platform cannot do on JinX is added to Platform when any
Linux would want it, and to a JinX package when only JinX does (the menu bar and
window-management protocols).

**Windows come through Platform's own Wayland backend.** `platform-wayland`
speaks to the compositor itself, so the base has no SDL, and JinX's protocols
can be spoken where the windows are made. It opens `libwayland-client`,
`libwayland-cursor` and `libxkbcommon` as the program runs, which the compositor
needs as well. Where there is no GPU, Anbu draws in software and Platform hands
the compositor the pixels in shared memory.

**Sable's library, Anbu, Platform and the SDK are shared libraries of the system,**
in `/usr/lib`, from the recipe `jinx-libraries`: one copy on the disk and in
memory, and a fix in Anbu reaches every program with the next image. Sable
promises no stable binary interface, and the image needs none, since all of it is
built together by one compiler. A key in the file's name says what a library was
made of, and a program asks for that name, so what does not go together is not
run. A package of ours that two programs use is made there as well; one that is
a single application's own lies beside it, in its folder.
What is installed apart from the image is not built together with it, so an
update of the image would break it. Whether such an application carries its own
copies, or the image keeps the libraries of earlier releases, is still open.

The SDK names Anbu and Platform by commit, the ones `base/sources.json` pins,
and the recipe puts them where Sable keeps what it fetched from git, so it
builds without a network, and a new commit rebuilds only what is made with
it.

**A theme is data, and there is one of it.** The look is not compiled in. It is
one theme of the system's, tokens and stylesheets, that every application loads
and watches, so a change of it shows in every running application at once. Anbu
can switch a document's theme as it runs; what loads the system's and watches it
is [still to be written](https://github.com/Rikarin/JinX/issues/27).

**The typeface is Inter, and JetBrains Mono for code,** as in Den; both may be
shipped (SIL OFL 1.1). An application that names none gets them from Platform,
which looks for them first. Behind them is Noto, from which Platform
has a face for each script they lack and the emoji in color (`noto-fonts`, under
the same license), and DejaVu for signs. All of CJK is one file, which is mapped
and not read. A script whose face Platform does not look for yet shows boxes
([an issue there](https://github.com/SableLang/Platform/issues/2190)).

**The system is immutable.** `/usr` is a read-only image, there are two slots of
it, and an update replaces the other slot whole. Everything that changes is on
`/data`, which is Btrfs so that it can be snapshotted.

**The time zone is set as anywhere,** by `timedatectl set-timezone`, and the
wallpaper's hours follow within a minute. `/etc/localtime` is a link to a link in
`/var/lib/jinx`, which systemd is told to write instead; without one it is UTC.
The zones are compiled from the pinned releases of IANA.

**The locales are those of the languages that macOS has,** 33 of them in every
region glibc knows: 114, which take 54 MB, nearly all of it the order in which a
language sorts. All 326 would be 207 MB, a quarter of a root slot, and a language
can be added in the `glibc-runtime` recipe. The system's own is C.UTF-8, which
belongs to no region; who wants another sets `LANG` in `~/.zprofile`, until System
Settings has a page for it.

**Applications are bundles.** A signed `.app` directory that is installed by
copying it and removed by deleting it. An application is confined by default and
asks for what it needs.

**Both architectures, always.** arm64 and x86_64 come from one toolchain and one
set of recipes.

**Everything is pinned.** Nothing enters a build without a version and a sha256
in `base/sources.json`.

**Nothing is compiled that does not have to be.** The cross compiler is the LLVM
project's own release build. What ships in the image is built from source,
against JinX's glibc.

**Mesa brings GL for the compositor, and no Vulkan driver by default.** Anbu can draw
in software, so an image needs neither lavapipe nor the LLVM library it brings;
`scripts/build.sh --with-lavapipe` adds them. Mesa's drivers are for the GPU that
QEMU lends a virtual machine, and softpipe, to try things with. Those of real GPUs
come with the machines that [#9](https://github.com/Rikarin/JinX/issues/9) is to
name.

## Conformance

`jinx-conformance` says whether a running system is what this page promises:
files and who may use them, mounts, units, the kernel's options, accounts, names
on D-Bus, and that nothing can write to the system. Each check has passed, failed
or was skipped, with what was found, as text or with `--json`; the program ends
with 0 where none failed, 1 where one did, and 2 where it was called wrongly.

**A check is data, next to the component it is about,** in
`base/recipes/<name>/promises.json`, and the program knows only the
[few ways to look](../base/recipes/README.md#promises). So whoever changes a
component has what it promises before them, a component that is not in an image
is not checked there, and a new check compiles nothing. The other way, code from
each component in one program, would have had every component's package in it.
What none of the ways can see is asked of a program that can.

**What cannot be looked at is not taken for good.** A check is skipped only where
the one who asks may not look, which root always may. One that is written wrong
fails, and so does a system without any checks. The login check in a VM runs the
program as root and allows for nothing skipped.

The proof of concept's `Trinix.Conformance` was about something else, whether an
application's bundle is fit to be signed and installed. From it come the reasons
and the skipped checks; what looked at the running system was a self-test of
its own. Checks of bundles belong to
`src/Bundle`, with [signatures](app-bundles.md).

## Sable on JinX

JinX is an ordinary glibc Linux to Sable, so it has no target of its own: Sable
code is built for `aarch64-unknown-linux-gnu` and `x86_64-unknown-linux-gnu`,
with the released compiler. The same program built for
`aarch64-jinx-linux-gnu` comes out byte for byte the same.

A program that links JinX's own libraries, such as the compositor, is given
JinX's sysroot:

```sh
sable build --target aarch64-unknown-linux-gnu --sysroot <sysroot>
```

A recipe does that with `RECIPE_SABLE` and `jinx_sable_build`; see
[base/recipes](../base/recipes/README.md).

The `*-jinx-linux-gnu` triples are for the C and C++ of the base system, where
Clang picks its sysroot and flags by them.

Sable's library (0.30.1) needs `libc`, `libm` and `libgcc_s` at run time. The
base image has all three; the last is why the toolchain still builds GCC's
runtime libraries.
