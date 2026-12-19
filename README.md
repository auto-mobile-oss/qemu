# qemu (simee's software-mode build)

Prebuilt, patched `qemu-system-x86_64` for [simee](https://github.com/auto-mobile-oss/simee)'s
Android emulator, `emu`, in **software mode**.

## What it is for

`emu` doesn't emulate a CPU itself. Where the host has a hypervisor (Hypervisor.framework on macOS,
KVM on Linux, WHPX on Windows), it runs the guest on the real CPU. Some hosts have none: cloud VMs
without nested virtualization, Firecracker microVMs, many CI runners. On those, `emu` runs the guest
through QEMU's TCG, which translates x86_64 guest code in software.

This repository builds the QEMU that `emu` uses there: QEMU's pinned upstream release, checked
against its SHA-256, with simee's patches applied. simee's `emu-sdk` downloads a release, checks
each archive against the size and SHA-256 that simee pins, and installs it. A host then no longer
needs QEMU's build dependencies or a 3–10 minute source build before its first boot
([simee#4397](https://github.com/auto-mobile-oss/simee/issues/4397)).

A host with a hypervisor never uses this.

## Contents

| Path | What |
| --- | --- |
| `build.sh` | Builds QEMU: the pinned tarball (`VERSION`, `SHA256`), `patches/`, and simee's configure flags. It is a copy of simee's `scripts/qemu-build.sh`. |
| `patches/` | The patches every build applies. |
| `optional/` | Patches that were measured with no gain yet. They are applied only with `--also`. |
| `package.sh` | Turns a build into one relocatable archive. It bundles the shared libraries (everything except glibc's), sets `$ORIGIN` RUNPATHs and writes `BUILD-INFO.json`. |
| `.github/workflows/release.yml` | Builds `linux-x86_64` and `linux-arm64` on the oldest Ubuntu runners. It checks that the archive runs in a bare `ubuntu:22.04` container, and on a `simee-*` tag publishes a release. |

## Releases

A tag `simee-YYYY.MM.DD` publishes:

- `qemu-<qemu version>-<tag>-<host>.tar.gz`: one archive per host, holding `bin/qemu-system-x86_64`, `lib/`, `share/qemu/`, `COPYING` and `BUILD-INFO.json`;
- `qemu-<qemu version>.tar.xz`: QEMU's upstream source, as pinned;
- `qemu-<qemu version>-<tag>-patches.tar.gz`: the patches and scripts that turn that source into the binaries;
- `SHA256SUMS`.

simee pins one release by tag, with each archive's size and SHA-256. Changing the pin is a simee
pull request.

## Changing QEMU or the patches

Make the change in simee first (`scripts/qemu-build.sh`, `scripts/qemu/`), where it is measured.
Then copy it here and tag a release.

## License

QEMU is GPL-2.0 (`COPYING`). The patches are under the same license. Every release carries the
corresponding source next to its binaries.
