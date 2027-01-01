# ServiceHost

What every service of JinX shares. A new one is a [contract](../DBus/README.md),
what implements it, and a unit:

```sable
import ServiceHost

async fn main() -> Never {
    await ServiceHost(.System, stopsAfter: .seconds(30)).run { service in
        service.serve(SystemServer(ReleaseFile()))
    }
}
```

A contract that applications use goes into `src/Services`, which has no service in
it, and the SDK gives it a plain form: an application sees neither a connection
nor the name of a bus.

`src/SystemInfo` is a whole one, and `base/recipes/jinx-system-info` its recipe,
to start the next from.

## What it does

- **Starting.** It connects, runs the closure, takes the names of what is served,
  and tells systemd that it is ready. If any of that fails, the program ends with
  an error.
- **Stopping.** After `stopsAfter` without a call, and at the latest after twice
  that; or when systemd says so. It gives its names back, answers what was asked
  until there, and ends. A call that comes later starts it anew.
- **The bus going away** is a failure, so that the unit starts it again.
- **The watchdog** of a unit with `WatchdogSec=` is answered.

`service.staysWhile { ... }` keeps it from stopping for as long as it holds
something for someone, and `service.onLeft { name in ... }` tells of each that
leaves the bus, to let go of what was theirs. Leave `stopsAfter` out for a service
that always has something in memory that must last, or work that goes on after a
call was answered.

## What not everyone may do

A service that changes the system asks for each change whether its caller may:

```sable
guard try await service.allows("io.jinx.accounts.manage", "Add Ada Lovelace.") else {
    throw ServiceError(ServiceError.accessDenied, "nobody approved it")
}
```

Root may. For anyone else [`jinx-approval`](../Approvals) asks an administrator
for their password and shows the message, so say in it what will happen, with the
names. The action is described in a file of polkit's that the service's recipe
installs in `/usr/share/polkit-1/actions`, as `base/recipes/jinx-accounts` does.
Look at everything again after the answer: others were served meanwhile. The
client of such a call takes `patience: .minutes(2)`, or it gives up while someone
types.

What an application may is in the permissions it declared. A service that refuses for
the lack of one says which, `throw ServiceError.denied(.DevicesCamera, "a video call")`,
and the application reads it in `error.permission`.

## The log

`service.logger("name")` writes to the journal, or to standard error where systemd
did not start the program. Fields are fields of the journal:

```sable
logger.log(.Info, "chosen", [field("scheme", "dark")])
```

```
journalctl -u jinx-settings SCHEME=dark
journalctl METHOD=io.jinx.System.Release CALLER=:1.42
```

`LOGGER` is the logger's name. `CALLER` and `METHOD` are in each line that is
written while a call is answered, and in the one for a call that failed.
`SABLE_LOG=debug` in the unit's environment shows more.

## The files of a service

In `base/recipes/<name>`:

- `<name>.service`, with `Type=notify` and `User=` an account of its own.
- `io.jinx.<Name>.service`, by which the bus finds the unit for the name.
- `io.jinx.<Name>.conf`, by which only that account can have the name.

The account goes into `base/recipes/jinx-system`, with a fixed number.

## On the session's bus

`ServiceHost(.Session)` serves there, and is started by a call just the same. Its
unit is one of the user's own systemd: it goes to `/usr/lib/systemd/user`, has no
`User=`, and has `Slice=session.slice`. The bus finds it by a file in
`/usr/share/dbus-1/services`, without a `User=` too, and there is no policy: who
is on that bus is the user. `base/recipes/jinx-settings` is one.
