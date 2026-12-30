# Signing

How applications and their images are signed is in
[app-bundles.md](../docs/app-bundles.md): `src/Bundle` does it, and the base's build
signs the image's own at its end. Nothing signs the system's image yet. The rest of
the design comes from the proof of concept
([trinix2 signing](https://github.com/Rikarin/trinix2/blob/dd99e07/signing/README.md)).

| What | Mechanism | Enforced by |
|---|---|---|
| Base system image (A/B slots) | dm-verity root hash, signed | the kernel, at mount time |
| Installed app bundles | signed manifest and fs-verity | `open`, at every launch |
| Distribution images | detached signature over the payload | the installer, before the mount |

What holds from the start:

- **No invented crypto.** X.509, ECDSA, SHA-256, fs-verity and dm-verity. Only
  policy is ours: who may sign what, and what a failed verification does.
- **No key in the repository, ever.** `.gitignore` refuses key files under
  `signing/`, and all of `signing/local/`, where each machine's development
  authority goes. Public roots that images trust go in `signing/trusted/`.
- **No key in a build's layers.** A key reaches a build as a BuildKit secret,
  not a `--build-arg` or a `COPY`: `scripts/build.sh --signing <folder>`, with a
  folder that `jinx-bundle identity` made. Without it, as in CI, the build makes an
  authority in memory, has the image trust that alone, and forgets the keys.
- The production root never exists on a developer's machine, and the
  development root is trusted only by images built where it was made.
