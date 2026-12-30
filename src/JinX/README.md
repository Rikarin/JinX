# The JinX SDK

What an application for JinX is written with: one package, `jinx`, and one
import. Anbu's views and controls and Platform's windows come with it, at the
versions the system has. JinX's own applications are written with nothing else;
[Hello](../Hello) is the smallest.

How an application should look and behave is in [AGENTS.md](AGENTS.md).

## An application

`package.sb`, from another repository:

```sable ignore
dependencies: [
    .git("jinx", "https://github.com/Rikarin/JinX", rev: "<a commit>"),
    // For @markupCode alone, at the commit jinx names (Rikarin/JinX#140).
    .git("anbu", "https://github.com/SableLang/Anbu", rev: "<that commit>"),
],
generatorInputs: ["ui/"],
```

`ui/counter.axml`, the view. It reads a model, and calls it:

```html
@page
@param counter: Counter
<counter-page class="flex flex-col gap-4 p-6">
    <heading class="text-[28px] text-fg">@counter.count.value</heading>
    <Button variant="primary" on:click="@counter.add">Add One</Button>
</counter-page>
```

`src/main.sb`:

```sable ignore
import Anbu // for @markupCode, in its file alone (Rikarin/JinX#140)
import JinX

@markupCode
enum Views { }

final class Counter {
    let count: Signal<Int> = Signal(0)

    fn add() {
        count.value += 1
    }
}

fn main() -> Int {
    let views = AppViews(Views.markupFiles(), code: Views.markupCode(), components: Views.markupComponents())
    return App.run("com.example.Counter", .Window(Int2(300, 200)), views: views) { app in
        let counter = Counter()
        app.show("ui/counter.axml", "counter", counter)
        app.add(EditorCommand("count.add", title: "Add One", run: { counter.add() }), KeyChord(.Equal, .Control), to: "Count")
    }
}
```

That has a window, a menu under its name, File, Edit, Count and Help, light and
dark, and ⌘= in the menu and by the keyboard.

## What it is on the desktop

| Kind | What it is |
|---|---|
| `.Window(size)` | A window under a title bar |
| `.InsetWindow(size)` | One whose content reaches the top edge, with the window's buttons over it |
| `.Panel(size)` | A window that is answered and goes, without a title bar |
| `.Question(size)` | A panel that asks or tells one thing, always in that size |
| `.MenuBar` | Items beside the clock, and no window but those it opens |

## What is in it

| | |
|---|---|
| `App` | The application: its views, commands, menus, settings, questions, status items |
| `AppViews` | Its markup and style sheets, compiled with it |
| `Preferences`, `Setting` | What the user chose: typed settings in the desktop's store, kept from one start to the next |
| `FileDocument` | A document in a file: New, Open, Save, Save As, saving by itself, and the question before something is lost |
| `StatusItem` | An item in the desktop's bar, drawn by a view, with a panel |
| `SystemRelease` | What system it runs on |
| `SystemAppearance` | Whether the desktop is dark, for one that changes it |
| `People`, `SystemPeople` | Who uses this computer, and the lock before that is changed |
| `AppTrial` | The application without a window, for its tests |

What few applications need is imported by its own name: `Anbu.Charts`,
`Anbu.Symbols`, `Anbu.Controls.Advanced`.

## Its version

`0.x`: there is no promise yet, and what it hands out may change with any
commit, though not unseen. [api.txt](api.txt) has every public name, and
`api.sh` fails where the code differs from it.
