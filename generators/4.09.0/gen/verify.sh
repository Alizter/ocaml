#!/usr/bin/env bash
# Build the 4.09.0+dune package from its opam file with plain make (tarball +
# upstream patches + relocatable.patch + boot binaries), install to A, move to
# B, and check the moved compiler.
# Usage: verify.sh AGENT_DIR OCAML_CLONE VERSION CC
set -u
D=$1; ocaml=$2; v=$3; cc=$4
pkg=$D/packages/ocaml-base-compiler/ocaml-base-compiler.$v+dune
R=$D/verify/$v
rm -rf "$R"; mkdir -p "$R/src" "$R/t"
opam=$pkg/opam
cached() { echo "$D/cache/$(printf %s "$1" | sha256sum | cut -d' ' -f1)"; }
url=$(sed -n '/^url {/,/^}/s/.*src: "\(.*\)"/\1/p' "$opam")
tar xzf "$(cached "$url")" -C "$R/src" --strip-components=1 || exit 1
cd "$R/src"
for p in $(sed -n 's/^patches: \[\(.*\)\]/\1/p' "$opam" | tr -d '"'); do
  if [ "$p" = relocatable.patch ]; then f=$pkg/files/$p; else
    f=$(cached "$(sed -n "/^extra-source \"$p\" {/,/^}/p" "$opam" | tr -d '\n' | sed 's/.*src: *"\([^"]*\)".*/\1/')"); fi
  patch -p1 -s < "$f" || { echo "patch $p: FAIL"; exit 1; }
  echo "patch $p: ok"
done
commit=$(sed -n 's|.*raw.githubusercontent.com/dra27/ocaml/\([0-9a-f]*\)/boot/ocamlc"|\1|p' "$opam")
for f in ocamlc ocamllex; do
  git -C "$ocaml" show "$commit:boot/$f" > "boot/$f"
  want=$(sed -n "/^extra-source \"boot\/$f\" {/,/^}/s/.*sha256=\([0-9a-f]*\).*/\1/p" "$opam")
  [ "$(sha256sum < boot/$f | cut -d' ' -f1)" = "$want" ] || { echo "boot/$f checksum: FAIL"; exit 1; }
done
./configure --prefix="$R/A" --with-relative-libdir=../lib/ocaml --enable-runtime-search \
  --enable-runtime-search-target=fallback -C CC="$cc" > "$R/configure.log" 2>&1 \
  || { echo "configure: FAIL"; tail -20 "$R/configure.log"; exit 1; }
for t in core coreboot world world.opt; do
  make -j6 $t > "$R/make-$t.log" 2>&1 || { echo "make $t: FAIL"; tail -40 "$R/make-$t.log"; exit 1; }
  echo "make $t: ok"
done
make install > "$R/install.log" 2>&1 || { echo "install: FAIL"; tail -30 "$R/install.log"; exit 1; }
(cd "$R/A" && find . | sort) > "$R/installed-files.txt"
mv "$R/A" "$R/B"
export PATH=$R/B/bin:$PATH
unset OCAMLLIB CAMLLIB CAML_LD_LIBRARY_PATH OCAMLPARAM
cd "$R/t"
check() { local name=$1; shift; if out=$("$@" 2>&1); then echo "$name: ok ($(echo "$out" | tail -1))"; else echo "$name: FAIL"; echo "$out" | tail -15; fi; }
check "which" which ocamlc
check "ocamlc -version" ocamlc -version
check "ocamlc -where in B" sh -c 'w=$(ocamlc -where); echo $w; case $w in '"$R"'/B/*) true;; *) false;; esac'
check "ocamlopt -where in B" sh -c 'w=$(ocamlopt -where); echo $w; case $w in '"$R"'/B/*) true;; *) false;; esac'
echo 'let () = print_endline "hello"' > hello.ml
check "bytecode hello" sh -c 'ocamlc -o hello.byte hello.ml && ./hello.byte'
check "native hello" sh -c 'ocamlopt -o hello.opt hello.ml && ./hello.opt'
echo 'let () = Printf.printf "pid>0: %b\n" (Unix.getpid () > 0)' > u.ml
check "unix bytecode" sh -c 'ocamlc unix.cma -o u.byte u.ml && ./u.byte'
check "unix native" sh -c 'ocamlopt unix.cmxa -o u.opt u.ml && ./u.opt'
check "toplevel" sh -c 'echo "print_endline (string_of_int (40 + 2));;" | ocaml -stdin'
check "ocamlc.byte" ocamlc.byte -version
check "ocamldep.byte" ocamldep.byte -version
echo 'let () = print_endline "plugin loaded"' > plugin.ml
echo 'let () = Dynlink.loadfile (Dynlink.adapt_filename "plugin.cmo")' > main.ml
check "native dynlink" sh -c 'ocamlopt -shared -o plugin.cmxs plugin.ml && ocamlopt dynlink.cmxa -o main.opt main.ml && ./main.opt'
check "-custom unix" sh -c 'ocamlc -custom unix.cma -o uc u.ml && ./uc'
check "toplevel header" sh -c 'head -c 300 '"$R"'/B/bin/ocaml | strings | head -5'
check "hello.byte header" sh -c 'head -c 300 hello.byte | strings | head -5'
check "ocamlrun installed" sh -c 'ls '"$R"'/B/bin | grep ocamlrun | tr "\n" " "'
