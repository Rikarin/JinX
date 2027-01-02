# JinX

A Linux distribution that is one coherent system, in the way macOS is: its own
desktop, its own applications, its own SDK, and zsh in the terminal. Everything
above the base system is written in [Sable](https://github.com/Rikarin/Sable).

It is the second attempt. The first,
[trinix2](https://github.com/Rikarin/trinix2), proved the idea in C# and
PowerShell. JinX keeps its build system and its base, and does the rest again.

## Where it is

- **Here:** the cross toolchain, the base system's recipes, the disk image and
  its boot checks, all carried over from trinix2, with zsh added and .NET,
  PowerShell and the C# desktop taken out.
- **Also here:** the compositor, in Sable. It starts at boot and shows the
  windows of whatever is started, which so far is a test program.
- **Not here yet:** the rest of the desktop, the applications and the services.
  Each is an [issue](https://github.com/Rikarin/JinX/issues).

## Layout

| Path | What it is |
|---|---|
| `toolchain/` | The cross compiler (a pinned LLVM release) and the glibc sysroot, for arm64 and x86_64 |
| `base/recipes/` | One recipe for each package of the base system; [how to write one](base/recipes/README.md) |
| `base/sources.json` | Every upstream archive, pinned by version and sha256 |
| `src/ProtocolScanner/` | Writes the Sable that serves a Wayland protocol from the protocol's XML |
| `src/Shell/` | The desktop shell: so far the wallpaper and the bar at the top, on every screen |
| `src/Splash/` | The bar under the logo while the system starts |
| `src/TopBar/` | That bar: the system's menu, the active application's, one under its name, Help with its search, and the clock |
| `src/Theme/` | The look that the desktop and its applications share: colors, buttons, menus, dialogs and glass, for light and dark |
| `src/Wire/` | A small Wayland client, for the protocols that are JinX's own |
| `src/Wallpaper/` | The wallpapers, which change their colors with the time of day; `wallpaper-image` draws one into a file |
| [`src/JinX/`](src/JinX/README.md) | The SDK, the one package an application is written with: Anbu, Platform, and what every application shares: its menus and shortcuts, light and dark, a window of settings, a document and its file |
| `src/Bundle/` | An application as a folder, `<Name>.app`: reading, signing, verifying and opening it (`open`); [the format](docs/app-bundles.md) |
| `src/BundleTool/` | From a Sable package to a signed application and its image: `jinx-bundle`, and `sable bundle` |
| `src/Sandbox/` | `jinx-confine`, which closes an application in: its own files, a window, and nothing else of the machine |
| `src/Gate/` | `jinx-gate`, by which an application that is closed in asks for its settings and for files, and nothing else |
| `src/OpenDialog/` | The window in which `open` asks about an application's first start, says why one does not start, and that one quit unexpectedly |
| `src/Hello/` | The smallest application on that, which the graphics check clicks and types into |
| `src/Calculator/`, `src/CalculatorEngine/` | The calculator, and what it works out |
| `src/Chess/`, `src/ChessEngine/`, `src/ChessPreview/` | Chess, its rules and the player, and what its files look like |
| `src/Meters/`, `src/Readings/` | The machine's state in the menu bar, and what is read of it from `/proc` and `/sys` |
| `src/ActivityMonitor/` | What the machine does and which application does it |
| `src/Console/` | What the system and its programs wrote in the journal, and what crashed |
| `src/Terminal/` | The user's shell, in tabs and panes |
| `src/Files/`, `src/FileWork/` | The files on the machine, and what copies, moves, trashes and undoes |
| `src/WorkProgress/` | The window that says how far a copy or a deletion is, for Files and the desktop |
| `src/Glance/`, `src/GlanceService/` | A look at what is in a file without opening it, and the service that has it made, by a program closed in with that file |
| `src/GlancePanel/` | The window of such a look, and icons that are one, for Files and the desktop |
| `src/Beacon/` | `jinx-beacon`, the search index: the names of the user's files and what is in them, applications, and what these add |
| `src/SearchPanel/` | The desktop's search window, by Command-Space: what is typed, what is found, and sums |
| `src/TextEdit/` | Plain texts in any encoding, Markdown and RTF |
| `src/Scanner/` | Pages from a scanner on the local network, kept as a PDF file or as pictures |
| `src/Spaces/` | Where windows and desktops are in the overview, and how one desktop slides to another, without a screen |
| `src/Notices/` | The notifications that programs send: the service on the bus, who may, what is kept, and Do Not Disturb |
| `src/NoticeCenter/` | The same as they are seen, in the corner and behind the clock |
| `src/ShellLink/` | How the user arranged the desktop, as the settings service keeps it |
| `src/Players/` | What plays: the programs on the session's bus that speak MPRIS |
| `src/LoginPanel/` | Who is there, and their password: what the login window and the lock screen show |
| `src/ControlCenter/` | What is changed often, behind a sign beside the clock |
| `src/Sound/` | What there is to play on and how loud, for the session; the system's own sounds |
| `src/CapturePanel/` | Pictures of the screen as they are chosen, seen in the corner, and asked about |
| `src/Folders/` | What is in a folder and what can be chosen there, without a window |
| `src/Picker/` | The window in which files and folders are chosen, for every application |
| `src/Conformance/` | `jinx-conformance`, which checks a running system against what each component promises in its `base/recipes/<name>/promises.json` |
| [`src/DBus/`](src/DBus/README.md) | D-Bus in Sable: a connection, and `@service`, which makes a client and a server of a contract |
| `src/DBusTesting/` | A bus within a test, and the tests of `src/DBus` that need one |
| [`src/ServiceHost/`](src/ServiceHost/README.md) | What every service shares: it is started by a call, says when it is ready, logs who asked for what, and stops when idle |
| `src/Services/` | The contracts of the services, which the SDK asks for an application |
| `src/Network/` | `jinx-network`, which has systemd-networkd, iwd, WireGuard and the firewall do what the user wants, and says how the computer is connected |
| `src/Bluetooth/` | `jinx-bluetooth`, which has BlueZ connect the devices that the user wants, and asks what a pairing needs |
| `src/Disks/` | `jinx-disks`, which mounts sticks, disks, images and folders that other computers share, and lets go of them |
| `src/Installer/` | `jinx-installer`, which puts an application into `/Applications` |
| `src/Nearby/` | `jinx-nearby`, which has Avahi find what others on the local network offer, and announce this computer and what its applications offer |
| `src/Printing/` | `jinx-printing`, which has CUPS print for the user, and finds the printers that need no driver |
| `src/PrintPanel/` | The dialog for how something is printed, for every application |
| `src/PrintPages/` | `jinx-print-pages`, which makes the pages of a text, as a PDF file |
| `src/DeviceLink/` | The displays, lights, keyboards and pointers of the desktop, as the shell offers them on the session's bus, and what its battery says |
| `src/PowerMode/` | `jinx-power-mode`, which has the computer save power |
| `src/SystemInfo/` | `jinx-system-info`, the first of them: what system this is |
| `src/Accounts/` | `jinx-accounts`, which adds, changes and removes the people who can log in |
| `src/AsCaller/` | `jinx-as-caller`, by which a unit of the system does something as whoever asked for it |
| `src/Login/` | `jinx-login`, which shows the login window and starts and ends the desktop of each user |
| `src/Approvals/` | `jinx-approval`, by which an administrator says yes with their password, under polkit's name on the bus, and `sudo` |
| `src/Approval/`, `src/ApprovalDialog/` | What it and the shell say to each other, and the shell's dialog |
| `src/SystemSettings/` | The settings of the computer: how it looks, who uses it, and what it is |
| `src/Settings/` | The desktop portal, over D-Bus: the user's settings, so far whether the desktop is dark, and the questions for files, which it passes to the picker |
| `src/Compositor/` | The window server, on wlroots; tested, with the shell, without the image by `scripts/test-compositor.sh` |
| `image/` | The disk image: partitions, boot entries, boot checks; [its design](image/README.md) |
| `signing/` | What gets signed, and the rules about keys |
| `docker/` | The containers all of it is built in |
| `docs/` | [The design](docs/design.md) |

## Building

Docker with buildx is all it needs, with about 40 GB of free disk. The compiler
is downloaded; glibc, the kernel and the rest of the base are compiled, so the
first build takes a while.

```sh
scripts/build.sh all --verify      # this machine's architecture; --arch for another
scripts/run-vm.sh                  # boot it; log in as jinx / jinx, leave with Ctrl-A X
scripts/build.sh image --for-people   # one without that account: it asks for the first
scripts/run-vm.sh --login-check    # boot it unattended and check the login shell
scripts/run-vm.sh --graphics-check # the same, and look at a window on its screen
```

`scripts/check.sh` takes seconds and needs only `shellcheck` and `python3`. Run
it before a commit.
