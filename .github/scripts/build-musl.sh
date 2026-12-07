#!/usr/bin/env bash
#
# Build tico, tcat and ttee for a *-unknown-linux-musl target and check
# that each result is a fully static executable (no ELF interpreter, no
# shared-library dependencies) that actually runs.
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

"$@" --release --locked --target "$target"

for b in tico tcat ttee; do
  f="target/$target/release/$b"
  echo "== $f"
  file "$f"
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
