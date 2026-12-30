# Application bundles

What an application is on disk, what its signature covers, and how one is handed
on. This page is the format; [`src/Bundle`](../src/Bundle) reads, signs and
verifies it, with no package but Sable's own library, since what decides whether
a program runs has to be small. It comes from trinix2's
[app bundles](https://github.com/Rikarin/trinix2/blob/dd99e07/docs/app-bundles.md);
[the end](#what-differs-from-trinix2) says what differs.

Nothing in the image signs or asks for a signature yet: signing our own
applications is [#36](https://github.com/Rikarin/JinX/issues/36), and `open`
refusing what is not signed is [#37](https://github.com/Rikarin/JinX/issues/37).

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
| `documentTypes` | Optional: `[{"name": "Text", "extensions": ["txt"]}]` |
| `permissions` | Optional: what it asks for, by the names below |
| `usageDescriptions` | Optional: for a permission's name, why it asks, in words the user reads |
| `minimumSystemVersion` | Optional: the oldest JinX it runs on, as `version` is written |

Other names are passed over, for the format to grow. A path has no empty part, no
`.` or `..`, and no backslash.

**Permissions** are `display`, `network.client`, `network.server`, `files.home`,
`files.removable`, `devices.camera`, `devices.microphone`, `devices.location`,
`devices.usb`, `system.notifications.critical`, `system.automation`,
`system.background`, `system.capture` and `system.input`. They are under the
signature, so to rename one is to change the format. None is enforced yet
([#57](https://github.com/Rikarin/JinX/issues/57)). One that a system does not
know is refused with the words that the application is for a newer JinX, and only
once the signature has shown that it is the developer who asks.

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
one root. **Two builds are the same if their roots are.** Their files are not:
ECDSA draws at random, and `signedAt` is in the list.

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
2. The first certificate leads to a root in `/usr/share/jinx/pki/roots`, at this
   time, and says that it is for signing code. The others in the file may be on
   the way, and are not trusted for being there.
3. The signature is of the bytes of `manifest.json`. Only now is it read.
4. The list is of this identifier and version, has no path that leads out, and has
   the root of its own files.
5. The folder has these files and no others, of these sizes, that run or do not,
   with these hashes. `Info.json` is hashed as it was read in step 1, so what is
   told of the application is what was signed.
6. It asks for no permission that this system does not know.

What fails has a name (`BundleFailure`), since one that was changed and one from
somebody unknown are different news. Not covered: whether a certificate was
revoked ([#37](https://github.com/Rikarin/JinX/issues/37)), and a file that is
changed between this and its being run, which only the kernel can prevent, with
fs-verity.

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

## What differs from trinix2

- The image is `.jdi` and ends with `JINXDIMG`; `.tdi` and `TRINIXDI` stood for
  Trinix. Its end has sizes and no places, which had to be checked against each
  other and could leave bytes that nothing accounted for.
- A file beside the signature is found. There it was passed over.
- Pipes, sockets and devices are refused, not only links.
- A certificate has to say that it is for signing code. There one that said nothing
  was taken.
- A system 0.4-rc1 was older than 0.3 there, while 0.3.1-rc1 was not.
- `usageDescriptions` stays; `shortVersion` and `categories` do not, as nothing
  reads them.
