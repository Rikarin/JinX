# Writing an application for JinX: notes for coding agents

This is for everything under `src/` that a user opens from the dock. The rules
of the whole repository are in [AGENTS.md](../../AGENTS.md) and hold here too.
[`src/Hello`](../Hello) is the smallest application that follows this page:
copy how it is laid out. For a large one, read
[Den](https://github.com/SableLang/Den) and its `ui/`; for the markup,
[Anbu's page](https://github.com/SableLang/Anbu/blob/master/docs/04-markup.md).

## Layout

| Path | What it is |
|---|---|
| `package.sb` | Depends on `../JinX`, which brings Anbu; `generatorInputs: ["ui/"]` has the views compiled |
| `src/<Name>App.sb` | The package's library: the `@markupCode` enum, and `build`, which shows the views and adds the commands |
| `src/bin/<program>.sb` | `main`, which only runs that: a test can build the application without it |
| `src/<Model>.sb` | What the application knows and does, a type a file |
| `ui/<name>.axml` | The window and its other documents |
| `ui/components/` | Components: a row, a key, a square of a board |
| `ui/<name>.acss` | Only what utilities cannot say |
| `tests/` | Tests of the model, and of the views without a window |

What needs no window (a calculator's arithmetic, the rules of chess) is a
package of its own beside the application, which imports neither Anbu nor
Platform. It is tested by itself, in seconds, and something else can use it.

## Ground rules

- **The view is markup.** Elements are made in code only where markup cannot.
  Handlers, text and rows are bound with `@`, never written into elements by
  hand after they are found.
- **Style is utility classes in the markup:** `class="flex gap-2 p-4 text-muted"`.
  Classes that belong together, or that hang on a state, go into the component's
  `<style>` by `@apply`. A sheet of its own is the exception.
- **Colors are tokens,** from [`src/Theme`](../Theme/src/Colors.css): `bg-surface`,
  `bg-raised`, `text-fg`, `text-muted`, `border-line`, `bg-accent`. A color
  written out is wrong in one of the two themes. One that only this application
  has (the squares of a board) is a variable with a value for light and for dark.
- **Dark is the primary theme.** Look at it first, then at light.
- **What only a view needs is in its `@code`,** as in Den: a press, a hover, a
  text worked out for one row. The model is given as a `@param`, and a component
  tells its parent by an `@event`.
- **State a view reads is a `Signal`** in the model; the view follows it.
- **Use Anbu's controls.** Look in `Anbu.Controls` and `Anbu.Controls.Advanced`
  before making one. What is missing and any application would want belongs in
  Anbu: open an issue there, and say so, rather than build a rival here.

## What the package does for you

`App.run` gives an application its window, its colors, and these; none of it is
made again:

- **Menus.** The desktop adds the one under the application's name (About, Hide,
  Quit), Window and Help. What an application puts in a Window menu of its own is
  shown in the middle of that one. The package adds File with Close Window, and Edit with Undo to
  Select All, which work on what has the focus.
- **Commands.** `app.add(command, chord, to: "View")` puts one in a menu and
  binds its shortcut. Everything a user can do is a command, so that Help's
  search finds it. Write `.Control` in a chord: it is ⌘ on the desktop.
- **Settings.** `app.addSettings("Text", icon: "mdi-format-text", "ui/settings.axml", …)`
  adds a page, and with the first the entry in the menu. The window is the same in
  every application, with the pages on the left as in System Settings: it keeps its
  size, and a long page scrolls. A page is one `settings-card` or more, and each
  control in it a line: a `Switch`, or a `LabeledContent` around another; give them
  no widths of the page's or colors. The icons are those of `AppViews(…, icons:)`.
  A setting works at once; there is no OK. It is made once, by
  `app.preferences.setting(name, standard, summary)`, with what it may be: a range,
  or one of several. Its `value` is what views show, and is the same in every window
  of the application; `changed` is for what more there is to do as it is changed
  elsewhere. `jinx-settings list io.jinx.<Name>` shows them, so the summary is for
  people. A test's `AppTrial` keeps none.
- **Documents.** Derive from `FileDocument`, call `touch` with each change, and
  `app.hold(document)`. New, Open, Open Recent, Save, Save As and the question before
  something is lost are then there. One whose `savesItself` is true is saved
  once nothing was changed for a moment, but not over what another program wrote.
- **Files of the user's.** An application sees what was chosen or opened in it until it
  is quit. What it needs again at the next start, a folder that it works in, it keeps
  by `KeptFiles.keep(path)`, writes down the path that this gives, and gives it back by
  `KeptFiles.release` once it is not used. The user can take it back at any time, so it
  may be gone.
- **Questions.** `app.dialogs`, never a window of your own.

An application never talks Wayland or D-Bus: what a service of the system knows
is asked through the SDK, as `SystemRelease` is, and what is missing there is
added to it. Nor does it draw its title bar, its corners or its shadow: those are
the compositor's. Only what is answered and
goes, as the file picker, is a panel without a title bar (`App.run(id,
.Panel(size), …)`): the class `window-drag` is on what moves it, and `window-glass` on the
one part that lets the desktop through.

A window whose content is its whole face, as the Calculator's, has the window's
buttons in it and no bar above (`App.run(id, .InsetWindow(size), …)`): the class
`window-bar` is on the strip at the top that has room for them, `window-drag` on
what else moves the window, and `no-drag` on what in it does not. A sidebar has
`window-glass`: the desktop shows through it, blurred. Everything beside it then
has a background of its own.

A second window, as Files' Get Info, is `app.openWindow(title, width:, view,
name, model)`: it has its buttons inset too, and is as high as what is in it.

An application that lives in the bar, as the [Meters](../Meters) do, has no window
(`App.run(id, .MenuBar, …)`). `app.showStatusItems` puts its items there, each
with a view that is drawn into the bar and one for the panel a press opens. In
the bar the ink is `var(--status-text)`, never the theme's; the panel lets the
desktop through, and the class `card` is on what groups things in it. A panel is
as wide as the item says and as high as what is in it. Its menu, Settings and
Quit, is made for it. It runs once: started again, as by its tile in the dock,
the one that runs shows its settings, or what `app.reopened` does.

What is worth a look at the dock goes on the application's tile: `app.dock.badge`
for a count that waits for the user, `app.dock.progress` for what takes long, and
`app.dock.add` for a command that makes sense without a window in front, such as
New Window.

**An application with one window for all** (`src/SystemSettings`) says so to
`App.run` by `runsOnce: true`. Another start comes to the one that runs, which
hears its arguments by `app.reopened`: `--pane=users` is how a link opens a part
of it.

**What waits keeps the program.** A program ends with its last task, so one that
listens or has a connection to a service would stay after its window has closed,
and with it what was unlocked. Let go of that in `app.ended`.

**What others on the local network offer** is `app.nearby("_ipp._tcp")`: keep it,
bind its `services`, and they come and go with the devices. `app.announce("_scores._tcp",
at: port)` has others find what the application offers at a port that it listens at
already, for as long as the answer is kept. Declare `network.local` for both. The user is
asked at the first of them, so make it where they see why: as they press Find Players,
not as the application starts. They may say no: show `isRefused` in words, and where that
is changed (Privacy & Security in System Settings). Connect to one of the `addresses`, the
first first. Nothing here is a secret or proves who someone is: anyone on the network sees
it, and may say the same.

**What is printed** goes to `app.print(title, text)`, a `PrintText` of spans as a file with
text has, or to `app.print(title, pages: { sheet in … })` for pages that the application
makes itself, as a PDF file of the size of `sheet`. Put it at File, Print…, with
Command-P. The system asks which printer, how many and where to; the application is only told
whether that was done. TextEdit has it (`src/TextEdit/src/PrintedText.sb`).

**A control whose caption is beside it** has its name for a screen reader by
`use:name="Printer"`, once `types.registerNames()` was called where the application
registers its elements.

**Icons are Material Design Icons,** from Anbu's symbols
(`SymbolLibrary.material`, as in `src/Picker/src/PickerApp.sb`), and one is drawn
only where there is none. The recipe ships their license. Folders and files are
pictures instead: `FolderItem.art`, after `app.addPictures(FileArt.pictures)`.

**Buttons have Den's look** from the theme (`src/Theme/src/Controls.css`), and so has
a `Select` with its list. The default one is `variant="primary"`, one that loses something
`danger`, and a flat one, as in a list, a grid or a toolbar, `subtle`. The class
`bezel` is on what holds several controls and looks like one button.

A question (`app.dialogs`) is a small panel by the theme: ask in the title, and
say in one line of the message what follows from the answer.
Scroll bars are the theme's too: slim, and gone a second after the last move.

## How it behaves

- As a Mac user expects: the same shortcuts, the same place in the menus, the
  same words. Look up what the counterpart does before deciding. Never its
  artwork, icons, fonts, sounds or name.
- The keyboard is enough for everything. The focus is always visible. Return
  presses the button with `isDefault="true"`, and Escape the one with `isCancel`.
- A control has a name for the screen reader, also when it shows only an icon.
- It fits its smallest window, and a larger one is used.
- The frame loop never waits: what takes long runs in a task that can be
  canceled, and wakes the loop with its answer.
- What is not there yet is left out or says so. No made-up data, no menu entry
  that does nothing.

## Format and check

`sable fmt` and `sable check --deny-warnings` are for the `.sb` files. The markup
and its sheets have their own, in [Anbu's tool](https://github.com/SableLang/Anbu)
at the commit we pin (`sable build --bin anbu` there), from `src`:

```bash
anbu fmt Hello/ui
anbu check Hello/ui JinX/ui     # with ours, which says what `text-muted` and such are
```

## Tests

- The engine is tested as deep as it goes: tables of known answers, and
  properties over random input with a fixed seed.
- The application runs without a window over `AppTrial`, as
  [Hello's tests](../Hello/tests/HelloTests.sb) do: choose from the menus, press
  keys, read what is shown. `expect(app.viewProblems.isEmpty)` in every
  application: it says what is wrong in the markup.
- What is nearby in a test is what it says: `trial.nearby.put("Lab", "_scores._tcp")`
  and `remove`, `refuse` for a user who says no, and `offers` for what the application
  announces ([NearbyTests.sb](tests/NearbyTests.sb)).
- What is printed in a test is answered by `trial.printing`, which has what was asked and
  the text or the bytes of it ([PrintingTests.sb](tests/PrintingTests.sb)).
- No test waits for the clock. A computer that thinks is given a depth or a
  count, never a number of seconds.
- Look at it. Say in the report what was seen, in which theme and at which size,
  and what was not tried.

## Getting it into the image

An application is a folder, `<Name>.app`, which [`src/Bundle`](../Bundle) reads,
packs and opens. Beside `package.sb` are:

- `Info.json`: what it is, as [Hello's](../Hello/Info.json). `documentTypes` has
  the files it opens: `[{"name": "Text", "extensions": ["txt"]}]`. `open` gives
  them as arguments, which `App.run` opens. `previews` names a program that shows
  what is in such a file where it is not opened, for Files and the desktop: a few
  lines over [`src/Glance`](../Glance), apart from the application, as
  [Chess](../Chess/src/bin/jinx-chess-preview.sb) has. Nothing in it may wait for a
  window, the network or another file, as it has none.
- `<id>.svg`: its icon, drawn for JinX as the others are: 128 × 128 with a tile
  of 108 × 108 and round corners of 26, a clear color that is lighter at the
  top, a bright edge, and one raised shape with a soft shadow. No outlines, and
  it can be told from the others at 16 pixels.

`sable bundle` makes a signed `<Name>.app` of it, for a machine of your own
([Making one](../../docs/app-bundles.md#making-one)). `.Question(size)` is the kind
of a window that only asks one thing.

A recipe of a few lines packs it with `jinx_sable_application`, as `jinx-hello`
does. It gets no unit and no socket of its own. What came with it is read from
`$JINX_BUNDLE/Contents/Resources`, never written to.
