# Application bundles

What an application is on disk, what its signature covers, and how one is handed
on. This page is the format; [`src/Bundle`](../src/Bundle) reads, signs and
verifies it, with no package but Sable's own library, since what decides whether
a program runs has to be small. [`src/BundleTool`](../src/BundleTool) makes and
signs one, and `open` starts what is signed and nothing else. It comes from trinix2's
[app bundles](https://github.com/Rikarin/trinix2/blob/dd99e07/docs/app-bundles.md);
[the end](#what-differs-from-trinix2) says what differs.

## Making one

A package with an `Info.json` beside its `package.sb`, and the icon that names,
becomes a signed application by one command:

```bash
jinx-bundle build src/Hello --image
```

It has Sable build the package, and leaves `Hello.app`, and with `--image`
`Hello.jdi`, in the package's `target/bundles`. A folder `Resources` goes along if
there is one. `sable bundle` is the same for the package it is run in, once the
tool is installed (`sable install --path src/BundleTool`) or is among the package's
`tools:`, as in [Hello](../src/Hello/package.sb). Den runs it from there too: its
Packages window lists a package's tools.

| Command | |
|---|---|
| `build [<package>]` | Builds, packs and signs |
| `pack <package> --program <file> --output <folder>` | The same of a program that is built already |
| `sign <application> ...` | Signs again, in place of the signature there is |
| `verify <application or image> ...` | Who signed it, if it is whole and they are trusted; `--pki` goes by another folder than the system's |
| `image <application>` | Its image; it needs `mkfs.erofs` |
| `show <application>` | What it says it is |
| `identity <folder>` | A new authority, and a developer it vouches for |
| `revoke <certificate or application> --output <list>` | A list by which systems no longer trust a signer |

Who signs is a folder with `developer.pem`, `developer.key` and `root.pem`, given
with `--identity` or in `JINX_IDENTITY`. Without one it is this machine's own, in
`~/.local/share/jinx/signing`, made the first time.

**For an editor** each has `--json`, and goes by `SABLE_MESSAGE_FORMAT`, which
`sable --message-format json bundle` sets. It passes on what Sable says of the
build, and adds an object to a line: `{"type": "bundle", "path", "identifier",
"name", "version", "architecture", "signer", "root"}` and `{"type": "image",
"path", "identifier", "version"}`. An error is a `diagnostic`, as Sable's are.

## Opening one

`open` takes an application, files, folders and links, and finds who opens each by
their `Info.json`: the application that the user chose for that kind of file or link
(`~/.config/jinx/default-applications`), and else the first in the order of the
folders. `open -a
<name>` names it. In a terminal and from the desktop it is the same request at
`/run/jinx/open`, and what answers there does all of this each time:

1. It is the application of its identifier in one of the folders for them, so that
   none passes for the system's.
2. It is signed, whole, and by somebody trusted who was not revoked
   ([below](#verifying)).
3. It is for this version of the system and this processor.
4. If it did not come with the system, the user has said yes to it once. That is
   kept by its identifier and who signed it, so another version is not asked about,
   and one from somebody else is.

A mark on what was downloaded would be lost by whoever unpacks it, so all that is
not the system's is asked about, wherever it is from. What is refused is told with
what can be done: in the terminal, or in a window where it was opened from the
desktop.

**Whom a machine trusts** is in `/usr/share/jinx/pki/roots`, where nothing can
write, and in `/var/lib/jinx-pki/roots`, where only root can. A developer has their
own machine open what they make by this:

```bash
sudo install -D -m 644 ~/.local/share/jinx/signing/root.pem /var/lib/jinx-pki/roots/own.pem
```

**Revocation** is by X.509 lists (CRL) in `revoked` beside either `roots`. One
counts if who issued the certificate signed it, however old it is: that no newer
one is here gives nobody their trust back. It is of a developer, with all they
signed, or of an authority with all its developers. Lists come with a system's
update or are put there; none is fetched yet.

## The folder

```text
Hello.app/Contents/
    Info.json                       what it is
    Bin/                            its programs
    Resources/                      its icon, and other files it reads
    _Signature/manifest.json        every other file, with its hash
    _Signature/manifest.sig         a signature of manifest.json
    _Signature/certificates.pem     who signed, then who vouches for them
```

A bundle has files and folders only. A link could lead out of it, and a pipe or a
device has nothing to sign: any of them is refused. `_Signature` has those three
files and no others, since no signature covers it. An empty folder is not
covered either, and one more or less is not noticed.

### Info.json

| Name | |
|---|---|
| `schema` | `jinx.bundle/1` |
| `identifier` | A name in reverse, `io.jinx.Hello`: two parts or more of letters, digits, `-` and `_` |
| `name` | What the user reads |
| `version` | Numbers with points between them, which can be put in order |
| `entryPoint` | The program, from the bundle's folder and in its `Contents` |
| `icon` | Optional: an SVG, from the bundle's folder |
| `documentTypes` | Optional: `[{"name": "Text", "extensions": ["txt"]}]`. One may have an `icon` too, an SVG from the bundle's folder that its files are shown by |
| `previews` | Optional: `[{"extensions": ["pgn"], "program": "Contents/Bin/chess-preview"}]`, a program that shows what is in such a file where it is not opened. It is started closed in, with that file and the bundle to read and nothing else ([design.md](design.md)) |
| `urlSchemes` | Optional: the links it opens, by how they begin, `["https"]` |
| `opensFolders` | Optional: `true` for what shows folders |
| `permissions` | Optional: what it asks for, by the names below |
| `usageDescriptions` | Optional: for a permission's name, why it asks, in words the user reads |
| `minimumSystemVersion` | Optional: the oldest JinX it runs on, as `version` is written |

Other names are passed over, for the format to grow. A path has no empty part, no
`.` or `..`, and no backslash.

**Permissions** are `display`, `network.client`, `network.server`, `network.local`, `files.home`,
`files.removable`, `devices.camera`, `devices.microphone`, `devices.location`,
`devices.usb`, `system.notifications.critical`, `system.automation`,
`system.background`, `system.capture` and `system.input`. They are under the
signature, so to rename one is to change the format. An application is closed in
([design.md](design.md)), and has a window without asking. `network.client` and
`network.server` let it onto the network, the one as the other, and `files.home` to
the user's files. With `network.local` it may ask who is on the local network and be
found there itself; the user is asked the first time, and can take it back in the settings. With `system.notifications.critical` its notifications may be
urgent. The others are not given to anyone yet. One that a system does not
know is refused with the words that the application is for a newer JinX, and only
once the signature has shown that it is the developer who asks.

Five more are for what comes with the system alone. A bundle from elsewhere that asks
for one is refused, and `jinx-bundle sign` makes none, but with `--system`, as the image's
build does:

| Name | What it gives |
| --- | --- |
| `files.all` | All files that the user can reach, as Files has them |
| `system.logs` | The system's log, to read |
| `system.readings` | How busy the machine is, and with what |
| `system.processes` | That, whose the processes are and what they have open, and to end the user's |
| `system.settings` | To change the desktop's settings, and to ask for the accounts and the password window |

**The system's version** is enough if it is not smaller, number by number; a part
that is missing is 0. What follows the numbers is passed over, so 0.4-rc1 counts
as 0.4: what needs 0.4 can be tried on it. Where a system has no version, nothing
is refused.

## The signature

`manifest.json` has every file outside `_Signature`, in the order of the bytes of
their paths:

```json
{
  "schema": "jinx.signature/1",
  "identifier": "io.jinx.Hello",
  "version": "1.0",
  "architecture": "arm64",
  "signedAt": "2026-12-30T12:00:00Z",
  "root": "b8c6477518a39a99…",
  "files": [{"path": "Contents/Bin/hello", "size": 72016, "executable": true, "sha256": "…"}]
}
```

`executable` is whether the owner may run it. `root` is of a tree as in RFC 6962:

```text
leaf = SHA-256(00 path 00 executable size hash)     executable: 1 byte, size: 8, the smallest first
node = SHA-256(01 left right)
```

A leaf and a node begin differently, so that no node passes for a file, and an odd
one is taken up as it is rather than paired with itself, so that no two lists have
one root. **Two builds are the same if their roots are.** With one key and one
`SOURCE_DATE_EPOCH`, which `signedAt` is then, they are to the last byte: a
signature's nonce is worked out from the key and what is signed (RFC 6979).

`manifest.sig` is ECDSA with P-256 and SHA-256, in DER, over the bytes of
`manifest.json` as they are in the file. There is no canonical form, and so none
to get wrong. By hand:

```bash
openssl x509 -in certificates.pem -pubkey -noout > key.pem
openssl dgst -sha256 -verify key.pem -signature manifest.sig manifest.json
```

### Verifying

Each step goes by what the one before has found:

1. `Info.json` can be read, and `_Signature` is whole with nothing beside it.
2. The first certificate leads to a root that is trusted, says that it is for
   signing code, and neither it nor one on the way was revoked. The others in the
   file may be on the way, and are not trusted for being there. That is asked at
   this time; for the system's own, which nothing can change, at the time they were
   signed, or a system that nobody updates would stop opening them one day.
3. The signature is of the bytes of `manifest.json`. Only now is it read.
4. The list is of this identifier and version, has no path that leads out, and has
   the root of its own files.
5. The folder has these files and no others, of these sizes, that run or do not,
   with these hashes. `Info.json` is hashed as it was read in step 1, so what is
   told of the application is what was signed.
6. It asks for no permission that this system does not know.

What fails has a name (`BundleFailure`), since one that was changed and one from
somebody unknown are different news. Not covered: a file that is changed between
this and its being run, which only the kernel can prevent, with fs-verity.

## Certificates

| | For | May vouch | Lasts |
|---|---|---|---|
| Root | authorities and developers | for one authority below it | 20 years |
| Authority | developers | for no other authority | 10 years |
| Developer | signing code, which is critical in it | for nobody | 5 years |

`SigningIdentity` makes them, with keys of P-256. A key's file is its owner's
alone from the moment it is there, and is never written over.
[signing/README.md](../signing/README.md) has where keys are and are not kept.

## The image

One file to hand an application on, `Hello.jdi`:

```text
an EROFS file system with Hello.app in it
the certificates, in PEM
a signature, in DER
64 bytes, numbers with the smallest byte first:
    0   8  the size of the file system
    8  32  its SHA-256
   40   4  the size of the certificates
   44   4  the size of the signature
   48   4  the format's version, 1
   52   4  64
   56   8  "JINXDIMG"
```

The kernel reads no further than the file system, so the file is mounted as it
is. The parts follow each other and are the whole file; one that does not add up
is refused. The signature is of `jinx.image/1`, a line's end, the size (8 bytes)
and the hash, and by the same certificates as a bundle's.

It has a signature of its own, besides the application's, to be verified before it
is mounted: that is when the kernel reads what somebody else wrote. Blocks are of
4096 bytes, since the kernel mounts none larger than its pages, and `mkfs.erofs`
would take the page size of the machine that builds.

A double click on one in Files shows what is in it, below `/Volumes`, and the
application is installed by dragging it onto Applications; `jinx-disks open` and
`jinx-installer` do the same in a terminal.

## What differs from trinix2

- The image is `.jdi` and ends with `JINXDIMG`; `.tdi` and `TRINIXDI` stood for
  Trinix. Its end has sizes and no places, which had to be checked against each
  other and could leave bytes that nothing accounted for.
- A file beside the signature is found. There it was passed over.
- Pipes, sockets and devices are refused, not only links.
- A certificate has to say that it is for signing code. There one that said nothing
  was taken.
- A system 0.4-rc1 was older than 0.3 there, while 0.3.1-rc1 was not.
- `open` asks at the first start, and goes by revocation lists. There it did
  neither.
- `usageDescriptions` stays; `shortVersion` and `categories` do not, as nothing
  reads them.
