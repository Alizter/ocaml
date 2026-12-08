#!/bin/sh
# usage: verify.sh VERSION
set -e
v=$1
A=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad/agent-414b
S=$(dirname $A)
P=$A/out/packages/ocaml-base-compiler/ocaml-base-compiler.$v+dune
url=$(sed -n '/^url {/,/^}/s/.*src: "\(.*\)"/\1/p' $P/opam)
tip=$(grep -o 'dra27/ocaml/[0-9a-f]*/boot/ocamlc' $P/opam | cut -d/ -f3)
tarball=$A/cache/$(printf %s "$url" | sha256sum | cut -d' ' -f1)
V=$A/verify/$v; rm -rf $V; mkdir -p $V/src $V/t
cd $V/src
tar xzf $tarball --strip-components=1
patch -p1 -s < $P/files/relocatable.patch
for f in ocamlc ocamllex; do
  git -C $S/ocaml show $tip:boot/$f > boot/$f
  want=$(sed -n "/extra-source \"boot\/$f\"/,/^}/s/.*sha256=\([0-9a-f]*\).*/\1/p" $P/opam)
  [ "$(sha256sum boot/$f | cut -d' ' -f1)" = "$want" ] || { echo "boot/$f checksum mismatch"; exit 1; }
done
./configure --prefix=$V/A --with-relative-libdir=../lib/ocaml --enable-runtime-search \
  --enable-runtime-search-target=fallback --docdir=$V/A/doc/ocaml -C > $V/configure.log 2>&1
make -j8 core > $V/make-core.log 2>&1
make -j8 coreboot > $V/make-coreboot.log 2>&1
make -j8 > $V/make.log 2>&1
make install > $V/install.log 2>&1
mv $V/A $V/B
echo "BUILD OK"
