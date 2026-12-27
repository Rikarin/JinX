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
goal. The C that came along from the proof of concept (`jinx-wl-demo`,
`jinx-vk-probe`) is there until Sable replaces it.

**The compositor calls wlroots directly.** The binding is generated from
wlroots' own headers by `sable bindgen` as the compositor is built, so struct
layouts follow the pinned version. The proof of concept had 2,000 lines of C in
between, because C# could not reach wlroots' structs and listeners. Sable can,
and `src/compositor` has no C. It serves JinX's own protocols, `jinx-shell-v1`
and `jinx-menu-v1`, in Sable too: `src/protocol-scanner` turns their XML into
Sable, as wayland-scanner does into C.

**The compositor draws the shadow, the application its title bar.** An
application says through `jinx-shell-v1` where its title bar, edges and close
button are, and the compositor does the dragging, the resizing and the clicking,
so a window can be moved even while its application hangs. The protocol's
capabilities name only what is drawn: a shadow. Rounded corners and blur need a
renderer that can clip, which pixman's in wlroots cannot.

For now Anbu's windows do this with what every Wayland compositor has: Platform
draws the bar and its buttons and asks for a move or a resize at a press, which
works on other desktops too. A window whose application hangs then stays where
it is; `jinx-shell-v1` comes with Platform's own Wayland backend
([Platform issue](https://github.com/SableLang/Platform/issues/1123)). A window
that does not speak it still gets a shadow.

**A client cannot watch or type for another.** The protocols for a virtual
keyboard, a virtual pointer and copies of the screen are served only with
`--testing`, which the unit does not have.

**zsh is the shell a user gets.** root keeps bash, so that a broken zsh can be
repaired, and `/bin/sh` is dash.

**Platform is the way to the system.** An application does not talk Wayland or
D-Bus itself. What Platform cannot do on JinX is added to Platform when any
Linux would want it, and to a JinX package when only JinX does (the menu bar and
window-management protocols).

**Windows come through SDL 3 for now.** Platform opens a window with SDL, so the
base has `libSDL3.so.0`, built for Wayland alone. A native Wayland backend in
Platform ([issue](https://github.com/SableLang/Platform/issues/1123)) is to
replace it: that takes a C library out, and gives control over
scaling, text input and JinX's own protocols that SDL does not. Where there is
no GPU, Anbu draws in software and Platform hands the compositor the pixels in
shared memory.

**Sable code is compiled into each application.** Sable's library, Anbu and
Platform are linked statically, and only C libraries are shared: Sable documents
no stable binary interface between its versions. A fix in Anbu's code reaches an
application when the application is built again.
This holds only if programs get small: a window with a button is 86 MB today,
since a program keeps modules it never uses
([Sable issue](https://github.com/Rikarin/Sable/issues/6518)). If that cannot be
mended, Anbu becomes a shared library that is built and updated with the system.

**A theme is data, and there is one of it.** The look is not compiled in. It is
one theme of the system's, tokens and stylesheets, that every application loads
and watches, so a change of it shows in every running application at once. Anbu
can switch a document's theme as it runs; what loads the system's and watches it
is [still to be written](https://github.com/Rikarin/JinX/issues/27).

**The system is immutable.** `/usr` is a read-only image, there are two slots of
it, and an update replaces the other slot whole. Everything that changes is on
`/data`, which is Btrfs so that it can be snapshotted.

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

**No Vulkan driver by default.** The compositor composites through pixman and
Anbu can draw in software, so an image for a machine without a GPU needs neither
lavapipe nor the LLVM library it brings. `scripts/build.sh --with-lavapipe` adds
them. Drivers for real GPUs are a separate matter.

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

A Sable program (0.27.0) needs `libc`, `libm` and `libgcc_s` at run time. The
base image has all three; the last is why the toolchain still builds GCC's
runtime libraries.
