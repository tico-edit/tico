#!/usr/bin/env bash
#
# Build tico, tcat and ttee for a *-unknown-linux-musl target and check
# that each result is an executable for that target's architecture (ELF
# class and machine), fully static (no ELF interpreter, no shared-library
# dependencies), and actually runs.
#
#   .github/scripts/build-musl.sh <target> [cargo-build-command...]
#
# The cargo command defaults to `cargo build`; pass e.g. `cargo zigbuild`
# for targets the host's musl-gcc can't compile C for. Used by both the
# release workflow (which then packages the binaries) and CI (so a grammar
# update that breaks the musl build is caught on the PR, not at release).

set -euo pipefail

target="$1"
shift
if [ "$#" -eq 0 ]; then
  set -- cargo build
fi

case "$target" in
  x86_64-*)  want_class=ELF64; want_machine='Advanced Micro Devices X86-64' ;;
  i686-*)    want_class=ELF32; want_machine='Intel 80386' ;;
  aarch64-*) want_class=ELF64; want_machine='AArch64' ;;
  *)
    echo "error: don't know the ELF class/machine for $target" >&2
    exit 1
    ;;
esac

"$@" --release --locked --target "$target"

for b in tico tcat ttee; do
  f="target/$target/release/$b"
  echo "== $f"
  file "$f"
  # Guards against e.g. a host x86_64 binary standing in for an i686
  # cross-build, which would also run (and pass the checks below) here.
  header="$(readelf -hW "$f")"
  class="$(sed -n 's/^ *Class: *//p' <<<"$header")"
  machine="$(sed -n 's/^ *Machine: *//p' <<<"$header")"
  if [ "$class" != "$want_class" ] || [ "$machine" != "$want_machine" ]; then
    echo "error: $f is $class/$machine, expected $want_class/$want_machine for $target" >&2
    exit 1
  fi
  if readelf -lW "$f" | grep -q 'INTERP'; then
    echo "error: $f has an ELF interpreter; it is not static" >&2
    exit 1
  fi
  if readelf -dW "$f" | grep -q '(NEEDED)'; then
    echo "error: $f depends on shared libraries; it is not static" >&2
    readelf -dW "$f" | grep '(NEEDED)' >&2
    exit 1
  fi
  "$f" --version
done
