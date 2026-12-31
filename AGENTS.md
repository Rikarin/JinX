# Working on JinX: notes for coding agents

JinX is a Linux distribution that behaves like macOS and brings its own desktop
and applications, written in [Sable](https://github.com/Rikarin/Sable).
[README.md](README.md) has the layout and the commands,
[docs/design.md](docs/design.md) the settled decisions, and
[base/recipes/README.md](base/recipes/README.md) how a package is built; this
file is what to hold to while changing things. Before writing an application,
read [src/JinX/AGENTS.md](src/JinX/AGENTS.md) too.

## Ground rules

- **What we write is Sable.** Not C#, and not C or C++ where Sable can do it.
  Upstream projects (the kernel, systemd, wlroots, Mesa) stay in the language
  they are in. The C from trinix2 (`jinx-wl-demo`, `jinx-vk-probe`) is waiting to
  be replaced: do not add to it what could be Sable. Shell is for recipes and
  build scripts.
- **Look for it before writing it.** Sable's library, then
  [Anbu](https://github.com/SableLang/Anbu) for UI, then
  [Platform](https://github.com/SableLang/Platform) for windows, input,
  clipboard, audio and dialogs. An application does not talk Wayland or D-Bus
  itself.
- **A gap is fixed in the project that has it.** What any Linux would want goes
  into Sable, Anbu or Platform; only what is JinX's alone (the menu bar and
  shell protocols, service contracts) lives here. A workaround may stay only
  with an issue that shows the gap and names every place the workaround is used,
  so it can be taken out.
- **Sable code targets the standard Linux triples,**
  `aarch64-unknown-linux-gnu` and `x86_64-unknown-linux-gnu`, with the released
  compiler. The `*-jinx-linux-gnu` triples are for the base system's C and C++.
- **A folder is called what its module is,** as in Sable's library: `src/TopBar`,
  `src/ChessEngine`, `src/Compositor/src/Wlroots`. An application's has the
  application's name (`src/Calculator`, whose module is `CalculatorApp`), and a
  program's that is no module its own. Packages stay in lower case with hyphens.
- **The compiler's version is in `sable-toolchain`,** which `sable` goes by here,
  and in the two `sable-*` pins of `base/sources.json`; `check.sh` holds them
  together.
- **Nothing unpinned enters a build.** Every download is in
  `base/sources.json` with a version and a sha256, and comes in through
  `jinx-fetch`. Compare a new hash with what upstream publishes.
- **Both architectures, always.** One recipe serves arm64 and x86_64; an `if`
  on the architecture needs a reason in a comment.
- **The system is read-only.** Nothing may write to `/usr` or `/etc` at run
  time. What changes is on `/data`, and units are enabled in the `jinx-system`
  recipe, since `systemctl enable` cannot run on the target.
- **zsh is the user's shell, root keeps bash, `/bin/sh` is dash.** The rescue
  path must not depend on zsh.
- **mac-like is how it behaves.** Never use Apple's artwork, icons, fonts,
  sounds or names in what ships.
- **Breaking changes are fine:** there are no users. No deprecation shims.
- **US spelling,** in code and in text: names, messages, comments, documents,
  issues (`color`, `behavior`, `license`, `center`, `initialize`). A name from
  outside keeps its own, such as trinix2's `20-localisation.md`.

## trinix2

[trinix2](https://github.com/Rikarin/trinix2) is the proof of concept this came
from. Its code and
[plan](https://github.com/Rikarin/trinix2/tree/dd99e07/docs/plan) are the
reference for behavior, and its tests are often the best specification. It
assumes C#, PowerShell and Vixen; where it disagrees with `docs/design.md`, the
design page wins.

- Link to it at commit `dd99e07`, not at a branch.
- "Phase N" in a comment here is a phase of its roadmap, not a milestone of
  ours.
- Port what the code does, not its shape: write the Sable that Sable's library
  would have.

## Building and testing

```bash
scripts/check.sh                                  # seconds; before every commit
scripts/update-sources.sh <name>                  # record the hash after a version bump
scripts/update-sources.sh --verify <name>         # download and check a pin
scripts/build.sh host-tools --verify              # minutes
scripts/build.sh toolchain --arch arm64 --verify
scripts/build.sh base image --arch arm64 --verify
scripts/run-vm.sh --arch arm64 --login-check      # also --check, --data-check, --graphics-check
scripts/live-vm.sh start                          # a window on this machine; push replaces a program in it
```

- **Everything is built in Docker.** Install nothing on the host for a build.
  The host scripts run under macOS's bash 3.2; those inside the containers may
  use a newer one.
- **`build.sh` stops where an earlier stage is stale,** and says which to name:
  each stage's image carries a hash of what it was made of. What a new stage is
  made of goes into `inputs` there; `scripts/test-build.sh` tries it, without a
  build.
- **Run the smallest thing that proves the change.** `check.sh` for metadata
  and scripts, the `base` stage for a recipe, a boot for units, `/etc`, the
  kernel's configuration or the image. A recipe can also be tried alone in a
  Debian container with a cross compiler, before the hours of a full build.
- **An image that has not been booted proves nothing about booting.** Say which
  stages and which architectures were built, and which were not.
- Never delete the build caches (`docker builder prune`, `.cache/`) to get past
  an error: they are hours of work, and may be other projects' as well.
- What a recipe built is kept in Docker's build cache, which Docker empties from
  the oldest on when it is over its limit (`builder.gc.defaultKeepStorage` in
  `daemon.json`). With 20 GB the whole base was compiled again and again; give it
  40 GB.
- The machine may be shared: `nice`, one image build at a time, and look at the
  free disk first. A full build wants about 40 GB.

## Recipes

- Answer every optional dependency explicitly. What `configure` finds by itself
  depends on what was built before, and the image then differs between a warm
  cache and a clean build.
- `jinx_check` asserts what would otherwise be found out in the VM: the right
  machine type, a module that loads under `$QEMU`, a symbol that must be
  exported. Cheap and specific.
- Do not pipe into `grep -q` or `head` under `pipefail`: they close the pipe
  early, and a check that passed is reported as failed. Capture the output
  first.
- What only some images need is `RECIPE_OPTIONAL=1` with a switch in
  `scripts/build.sh`, as `--with-lavapipe` is.
- The base stays small. A package that only one application needs belongs in
  that application's bundle.
- The three LLVM pins (`llvm-arm64`, `llvm-x86_64`, `llvm-project`) move
  together.

## Tests

- **Run only what a change affects:** `sable test --affected <base>` in each
  package that was changed, not every suite. `<base>` is a commit, such as
  `origin/master`; what is not committed counts too, and `--list` says which
  tests and why. CI runs all of them.
- The packages here are no workspace, so it does not look from one into another:
  after a change to `src/JinX` or `src/Theme`, run the tests of an application or
  two that show it.
- No test depends on the clock, the network or scheduling. In the VM, wait for
  a line with a time limit, never for a number of seconds.
- The console echoes what is typed at it. A boot check has the guest assemble
  its marker, so that the command itself never matches (`run-qemu.sh`).
- A security feature comes with the test that tries to get around it.

## Keys

- No private key in the repository, in a build argument or in an image layer; a
  build gets one as a BuildKit secret. [signing/README.md](signing/README.md)
  has the rules.
- No invented cryptography: only policy is ours.

## Commits and issues

- No `Co-Authored-By` lines in commit messages.
- An attribute (`@test`) or a unit name with an at sign is written in backticks
  wherever GitHub shows the text. Bare, it mentions the person of that name.
- `Fixes #N` only when every "Done when" item of the issue is truly met;
  otherwise `Part of #N`.
- A report or issue says what was not run or not verified, plainly.
- The issues are the roadmap, and #124 lists them by milestone. An issue's
  **Needs** come first.
- An issue labeled `decision` is settled by a person. Prepare it: try the
  options and recommend one. Then write the outcome into `docs/design.md`.

## CI

`build.yml` runs `check.sh`, verifies every pin, builds the build container and
runs the tests on both host architectures, on every push to `master` and every
pull request. `image.yml` builds everything and boots it, nightly at 03:00 UTC or
when dispatched (`gh workflow run image.yml --ref <branch>`): dispatch it for a
change to the toolchain, the base or the image, rather than waiting for the
night. It waits for no test: a program that fails one can be replaced in the VM
(`scripts/live-vm.sh push`), so an image says nothing about the tests. A failed
boot leaves its console as the artifact `serial-<arch>`; one that was dispatched
has the image for arm64 as `image-arm64`, for three days.

The x86_64 image and, but for pull requests, the x86_64 compositor's tests run on a
VM of ours with the label `jinx`, one at a time, and it keeps Docker's cache. No job
that a pull request can start may name that label.
