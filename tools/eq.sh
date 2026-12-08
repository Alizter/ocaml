#!/bin/sh
# usage: eq.sh VERSION
# Rebuild the source tree of the forward-layout package (as committed at
# FWD, the head of PR #13 before the backwards conversion) and of the
# backwards-layout package (working tree), and report any difference outside
# the paths the build never reads.
set -e
v=$1
S=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad
O=$S/overlays FWD=7583e32
W=$S/eq/$v; rm -rf $W; mkdir -p $W/fwd-pkg $W/A $W/B
rel=$(cd $O && ls -d packages/ocaml-base-compiler/ocaml-base-compiler.$v+dune/files packages/ocaml-compiler/ocaml-compiler.$v+dune/files 2>/dev/null | head -1)
rel=${rel%/files}
git -C $O archive $FWD $rel | tar x -C $W/fwd-pkg
fetchpath() { printf %s "$S/gencache/$(printf %s "$1" | sha256sum | cut -d' ' -f1)"; }
build_tree() { # PKGDIR DEST
  P=$1 D=$2
  url=$(sed -n '/^url {/,/^}/s/.*src: "\(.*\)"/\1/p' $P/opam)
  tar xzf $(fetchpath "$url") -C $D --strip-components=1
  for p in $(sed -n 's/^patches: \[\(.*\)\]/\1/p' $P/opam | tr -d '"'); do
    if [ -f $P/files/$p ]; then patch -d $D -p1 -s < $P/files/$p
    else
      purl=$(sed -n "/extra-source \"$p\"/,/^}/s/.*src: *\"\(.*\)\"/\1/p" $P/opam)
      patch -d $D -p1 -s < $(fetchpath "$purl")
    fi
  done
  tip=$(grep -o 'dra27/ocaml/[0-9a-f]*/boot/ocamlc' $P/opam | cut -d/ -f3 || true)
  if [ -n "$tip" ]; then
    for f in ocamlc ocamllex; do git -C $S/ocaml show $tip:boot/$f > $D/boot/$f; done
  fi
}
build_tree $W/fwd-pkg/$rel $W/A
build_tree $O/$rel $W/B
cd $W
diff -rq A B | grep -vE ' (A|B)/(\.github|tools/ci|tools/opam|appveyor\.yml|Changes|\.gitattributes|\.gitignore|\.gitmodules|\.mailmap|ocaml-variants\.opam|release-info|manual|testsuite|runtime/Mangling\.md|flexdll)([/:]| |$)|^Only in (A|B): (\.github|appveyor\.yml|Changes|\.gitattributes|\.gitignore|\.gitmodules|\.mailmap|ocaml-variants\.opam|release-info|manual|testsuite|flexdll)$|^Only in (A|B)/(tools|runtime): (ci|opam|Mangling\.md)$' > diffs || true
if [ -s diffs ]; then echo "$v: TREES DIFFER"; cat diffs; else echo "$v: build-relevant trees identical"; fi
rm -rf A B fwd-pkg
