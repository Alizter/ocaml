#!/bin/sh
# usage: bootstrap.sh VERSION [CC]
# Bootstrap boot/ocamlc and boot/ocamllex from refs/relocatable-src/VERSION in
# the release configuration (the opam package's relocatable configure flags),
# and commit them as refs/relocatable-boot/VERSION.
set -e
v=$1 cc=$2
S=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad
O=$S/ocaml
R=${PKGROOT:-$S/overlays}
P=$R/packages/ocaml-base-compiler/ocaml-base-compiler.$v+dune
grep -q "^url {" $P/opam || P=$R/packages/ocaml-compiler/ocaml-compiler.$v+dune
[ -f $P/opam ] || { echo "$v: no package in $R"; exit 1; }
flags=$(sed -n '/^build:/,/^install/p' $P/opam | grep -oE '"--(with-relative-libdir=\.\./lib/ocaml|enable-runtime-search[^"]*)"' | tr -d '"' | tr '\n' ' ')
W=$S/boot-work/$v
rm -rf $W; mkdir -p $W
git -C $O worktree remove --force $W/src 2>/dev/null || true
git -C $O worktree add -q --detach $W/src refs/relocatable-src/$v
cd $W/src
./configure $flags ${cc:+"CC=$cc"} > $W/configure.log 2>&1
make -j${JOBS:-6} core > $W/make.log 2>&1
make -j${JOBS:-6} coreboot >> $W/make.log 2>&1
grep -q "Fixpoint reached" $W/make.log || { echo "$v: no fixpoint"; exit 1; }
for f in ocamlc ocamllex; do
  if grep -q "$W" boot/$f || grep -q "$S" boot/$f; then echo "$v: boot/$f embeds a build path"; exit 1; fi
done
git add -f boot/ocamlc boot/ocamllex
tree=$(git write-tree)
src=$(git rev-parse HEAD)
commit=$(printf 'Bootstrap\n\nboot/ocamlc and boot/ocamllex bootstrapped (make core; make coreboot) from the\nprevious commit, configured as the opam package configures it:\n%s\n' "$flags" |
  GIT_AUTHOR_DATE=2026-12-08T12:00:00Z GIT_COMMITTER_DATE=2026-12-08T12:00:00Z git commit-tree $tree -p $src)
git -C $O update-ref refs/relocatable-boot/$v $commit
cd $S && git -C $O worktree remove --force $W/src
echo "$v: bootstrap commit ${commit%????????????????????????????????} ($(git -C $O diff --stat $src $commit | tail -1))"
