#!/usr/bin/env sh
# build.sh VERSION : tarball + patch + boot binaries -> configure, make, install
set -e
S=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad
A=$S/agent-414a
v=$1
P=$A/packages/ocaml-base-compiler/ocaml-base-compiler.$v+dune
url=$(sed -n '/^url {/,/^}/s/.*src: "\(.*\)"/\1/p' $P/opam)
tb=$A/cache/$(printf %s "$url" | sha256sum | cut -d' ' -f1)
cand=$(sed -n 's|.*dra27/ocaml/\([0-9a-f]*\)/boot/ocamlc"|\1|p' $P/opam)
B=$A/build-$v; rm -rf $B; mkdir -p $B/src
tar xzf $tb -C $B/src --strip-components=1
cd $B/src
patch -p1 -s < $P/files/relocatable.patch
git -C $S/ocaml show $cand:boot/ocamlc > boot/ocamlc
git -C $S/ocaml show $cand:boot/ocamllex > boot/ocamllex
PFX=$B/A
./configure ${EXTRA_CONF:+"$EXTRA_CONF"} --prefix=$PFX --with-relative-libdir=../lib/ocaml --enable-runtime-search \
  --enable-runtime-search-target=fallback --docdir=$PFX/doc/ocaml -C > $B/configure.log 2>&1
{ make -j8 core && make -j8 coreboot && make -j8; } > $B/make.log 2>&1
make install > $B/install.log 2>&1
echo "built $v"
