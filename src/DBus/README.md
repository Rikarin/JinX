# DBus

D-Bus in Sable, without libdbus: what one process asks of another.

## A service

A contract is a protocol, written once and used by both sides:

```sable
import DBus

@record
public enum Scheme: U32 {
    Unknown = 0
    Dark = 1
    Light = 2
}

@service("io.jinx.Look", name: "io.jinx.Settings", path: "/io/jinx/Settings", version: 1)
public protocol Look: Sendable {
    fn choose(_ scheme: Scheme) async throws
    @property fn scheme() async throws -> Scheme
    var changed: Signal<Scheme> { get }
}
```

Who has the service implements `Look` and lets it be called:

```sable
let connection = try await Connection.session()
connection.serve(LookServer(look))
try await connection.take(name: "io.jinx.Settings")
await connection.untilClosed()
```

A program does not end while a connection is open: one that only asks something
calls `connection.close()` after it. A service of the system has all of this from
[`ServiceHost`](../ServiceHost/README.md).

Who wants something of it has a `Look` too:

```sable
let look = LookClient(try await Connection.session())
try await look.choose(.Dark)
for await scheme in try await look.changed.values() { ... }
```

- A method is `async throws`, since the other side may take its time or be gone.
  On the bus it is called as it is here, with a capital letter;
  `@method("Other")` gives it another name.
- A call fails after 25 seconds without an answer. `LookClient(connection,
  patience: .minutes(2))` waits longer, as for one that asks the user something.
- `@property` makes a method without arguments a property of D-Bus, which
  `busctl` and others can read.
- `Signal<T>` carries one value, a record where there is more to say. `send(value)`
  tells all who listen, and `send(value, to: caller)` one of them.
- What crosses: numbers, `Bool`, `String`, `Duration` (as milliseconds),
  `ObjectPath`, `Variant`, lists and tables of these, and what is marked
  `@record`. A record's fields cross in their order. Only a record may be absent,
  as a list of none or one.
- An enum is its number. One from a later version of the contract is `Unknown`
  where there is such a case, and otherwise the call is refused.
- `version` goes up when the contract changes. `requireVersion()` throws if the
  service that answers is older than what the program was built with.

## Refusing

Throw a `ServiceError`, whose name and text reach the caller as they are:

```sable
throw ServiceError("io.jinx.Error.NoSuch", "there is no \(name)")
```

Where the caller lacks a permission, [`ServiceHost`](../ServiceHost/README.md) has
`ServiceError.denied(.DevicesCamera, "a video call")`: one of the permissions there
are, since an application could ask for no other. The caller finds it in
`error.permission`.

Anything else that is thrown was not meant: the caller is told only that it
failed, and `connection.onFailure` has the rest for the log.

`Caller.current` is who asks, by the name that the bus gave them, and
`credentials()` their user and process as the kernel told the bus. An argument
that says who calls proves nothing. Nor is there a contract that asks whether
something is allowed: do it, and have the service refuse.

## Handing over a file

A `BusFile` is an open file (D-Bus's type `h`). Who gets one uses it as it was
opened, and needs no right to the place it is at:

```sable
fn open(_ name: String) async throws -> BusFile                    // in the contract

return try BusFile.of(try File.open(path, options: .reading))      // in the service

let file = try (try await service.open("notes")).open()            // who asked
```

- Each side has its own, which is closed when nothing holds it any more.
- It can be in a record or a list, and not in a signal, which is for all who listen,
  nor a property, which is read along with all others.
- At most 16 go with one call or answer, as many as the bus lets through.
- What another hands over may be a pipe that never ends, or a file that it still
  writes to. A service looks at what it got before it waits for it.
- An application's gate passes none (`connection.passesFiles` is false there): a call
  with one throws `BusError.Unsendable`.

## An interface that is another's

One that is not ours, such as the desktop portal's, is a `ServedInterface`
written by hand; `src/Settings` has three. Calls to one are `Message.call(...)`
through `Connection.ask`.

## What it does not do

- Properties are read, not set, and do not tell of a change: a signal does.
