#!/usr/bin/env bash
# Package a build.sh result as one relocatable archive for simee's emu-sdk, plus the corresponding
# source (GPL-2.0: the pinned upstream tarball and the applied patches) and SHA256SUMS.
#
#   ./package.sh --version simee-2026.12.19 --host linux-x86_64 --out dist [--source]
#
# The archive holds bin/qemu-system-x86_64, lib/ (every shared library it loads except glibc's own,
# found with ldd, the binary's RUNPATH set to $ORIGIN/../lib with patchelf), share/qemu (firmware
# and keymaps from `make install`), COPYING and BUILD-INFO.json. It runs on a host with glibc as new
# as the build's and none of QEMU's build dependencies installed.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
version=
host=
out=dist
source=0

die() {
  echo "package: $*" >&2
  exit 1
}

while [ $# -gt 0 ]; do
  case $1 in
    --version)
      version=${2:?--version needs a value}
      shift 2
      ;;
    --host)
      host=${2:?--host needs a value}
      shift 2
      ;;
    --out)
      out=${2:?--out needs a directory}
      shift 2
      ;;
    --source)
      source=1
      shift
      ;;
    *) die "unknown argument $1" ;;
  esac
done
[ -n "$version" ] && [ -n "$host" ] || die "--version and --host are required"
command -v patchelf >/dev/null || die "missing: patchelf"

bin=$("$here/build.sh")
prefix=$(cd "$(dirname "$bin")/.." && pwd)
qemu_version=$(sed -n 's/^VERSION=//p' "$here/build.sh")
qemu_sha=$(sed -n 's/^SHA256=//p' "$here/build.sh")

name=qemu-$qemu_version-$version-$host
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
root=$stage/$name
mkdir -p "$root/bin" "$root/lib" "$out"
cp "$bin" "$root/bin/"
[ -d "$prefix/share/qemu" ] && mkdir -p "$root/share" && cp -R "$prefix/share/qemu" "$root/share/"

# Bundle every shared library except the C library's own (they must come from the host).
ldd "$bin" | awk '/=> \//{print $3}' | while read -r lib; do
  case $(basename "$lib") in
    libc.so.* | libm.so.* | libpthread.so.* | libdl.so.* | librt.so.* | ld-linux*.so.* | libresolv.so.*) ;;
    *) cp -L "$lib" "$root/lib/" ;;
  esac
done
# shellcheck disable=SC2016 # $ORIGIN is for the dynamic loader, not the shell.
patchelf --set-rpath '$ORIGIN/../lib' "$root/bin/qemu-system-x86_64"
# shellcheck disable=SC2016
for lib in "$root"/lib/*; do patchelf --set-rpath '$ORIGIN' "$lib"; done

cp "$here/COPYING" "$root/"
patches=$(cd "$here" && printf '%s ' patches/*.patch)
cat >"$root/BUILD-INFO.json" <<EOF
{
  "release": "$version",
  "host": "$host",
  "qemu_version": "$qemu_version",
  "qemu_sha256": "$qemu_sha",
  "patches": "${patches% }",
  "commit": "$(git -C "$here" rev-parse HEAD 2>/dev/null || echo unknown)",
  "glibc": "$(ldd --version | head -1 | awk '{print $NF}')",
  "built": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
EOF

# The binary runs from the staged tree with nothing else on the library path.
env -i "$root/bin/qemu-system-x86_64" --version >&2

tar -C "$stage" -czf "$out/$name.tar.gz" "$name"

# Corresponding source: the verified upstream tarball and the patches, beside the binaries. One
# host writes them (--source), so a release has one copy with one checksum.
if [ "$source" = 1 ]; then
  cache=${XDG_CACHE_HOME:-${HOME:-/tmp}/.cache}/simee/qemu
  cp "$cache/qemu-$qemu_version.tar.xz" "$out/"
  tar -C "$here" -czf "$out/qemu-$qemu_version-$version-patches.tar.gz" patches optional build.sh package.sh COPYING
fi

(cd "$out" && { sha256sum ./* 2>/dev/null || shasum -a 256 ./*; } | grep -v SHA256SUMS | sed 's# \./# #' >"SHA256SUMS.$host")
echo "$out/$name.tar.gz"
