#!/usr/bin/env bash
# extract.sh VERSION DIR: tarball + upstream patches + relocatable.patch + boot
set -eu
A=$(cd "$(dirname "$0")/.." && pwd); S=$A/..
v=$1; d=$2
pkg=$A/packages/ocaml-base-compiler/ocaml-base-compiler.$v+dune
url=$(sed -n '/^url {/,/^}/s/.*src: "\(.*\)"/\1/p' "$pkg/opam")
sum=$(sed -n '/^url {/,/^}/s/.*checksum: "sha256=\([0-9a-f]*\)"/\1/p' "$pkg/opam")
t=$A/cache/$(printf %s "$url" | sha256sum | cut -d' ' -f1)
[ "$(sha256sum < "$t" | cut -d' ' -f1)" = "$sum" ]
rm -rf "$d"; mkdir -p "$d"
tar xzf "$t" -C "$d" --strip-components=1
cd "$d"
pu="https://github.com/ocaml/ocaml/commit/4b4c643d1d5d28738f6d900cd902851ed9dc5364.patch?full_index=1"
grep -q 'patches: \["alt-signal-stack.patch" "relocatable.patch"\]' "$pkg/opam"
patch -p1 -s < "$A/cache/$(printf %s "$pu" | sha256sum | cut -d' ' -f1)"
patch -p1 -s < "$pkg/files/relocatable.patch"
commit=$(sed -n 's|.*raw.githubusercontent.com/dra27/ocaml/\([0-9a-f]*\)/boot/ocamlc"|\1|p' "$pkg/opam")
for f in ocamlc ocamllex; do
  git -C "$S/ocaml" show "$commit:boot/$f" > "boot/$f"
  want=$(grep -A3 "extra-source \"boot/$f\"" "$pkg/opam" | sed -n 's/.*sha256=\([0-9a-f]*\)".*/\1/p')
  [ "$(sha256sum < "boot/$f" | cut -d' ' -f1)" = "$want" ]
done
