#!/usr/bin/env bash
# Build a +dune package from its opam file with plain make (tarball + patch +
# boot binaries), install to A, move to B, and check the moved compiler.
# Usage: verify.sh VERSION [extra configure args...]
set -u
A50=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad/agent-50
v=$1; shift
pkg=${PKGROOT:-$A50}/packages/ocaml-base-compiler/ocaml-base-compiler.$v+dune
R=$A50/verify/$v${PKGROOT:+-alt}
rm -rf "$R"; mkdir -p "$R/src" "$R/t"
opam=$pkg/opam
url=$(sed -n '/^url {/,/^}/s/.*src: "\(.*\)"/\1/p' "$opam")
sum=$(sed -n '/^url {/,/^}/s/.*checksum: "sha256=\([0-9a-f]*\)"/\1/p' "$opam")
tarball=$(grep -l . "$A50"/cache/* 2>/dev/null | while read -r f; do
  [ "$(sha256sum < "$f" | cut -d' ' -f1)" = "$sum" ] && echo "$f" && break; done)
[ -n "$tarball" ] || { echo "no cached tarball for $url"; exit 1; }
tar xzf "$tarball" -C "$R/src" --strip-components=1
cd "$R/src"
patch -p1 -s < "$pkg/files/relocatable.patch" || { echo "patch: FAIL"; exit 1; }
commit=$(sed -n 's|.*raw.githubusercontent.com/dra27/ocaml/\([0-9a-f]*\)/boot/ocamlc"|\1|p' "$opam")
for f in ocamlc ocamllex; do
  git -C "$A50/../ocaml" show "$commit:boot/$f" > "boot/$f"
done
./configure --prefix="$R/A" --with-relative-libdir=../lib/ocaml --enable-runtime-search \
  --enable-runtime-search-target=fallback "$@" > "$R/configure.log" 2>&1 \
  || { echo "configure: FAIL"; tail -20 "$R/configure.log"; exit 1; }
if grep -q '"bootstrap"' "$opam"; then
  { make -j16 core && make -j16 bootstrap && make -j16; } > "$R/make.log" 2>&1 \
    || { echo "make: FAIL"; tail -30 "$R/make.log"; exit 1; }
else
  make -j16 > "$R/make.log" 2>&1 || { echo "make: FAIL"; tail -30 "$R/make.log"; exit 1; }
fi
make install > "$R/install.log" 2>&1 || { echo "install: FAIL"; tail -30 "$R/install.log"; exit 1; }
mv "$R/A" "$R/B"
export PATH=$R/B/bin:$PATH
unset OCAMLLIB CAMLLIB CAML_LD_LIBRARY_PATH OCAMLPARAM
cd "$R/t"
check() { local name=$1; shift; if out=$("$@" 2>&1); then echo "$name: ok ($(echo "$out" | tail -1))"; else echo "$name: FAIL"; echo "$out" | tail -15; fi; }
check "which" which ocamlc
check "ocamlc -version" ocamlc -version
check "ocamlc -where in B" sh -c 'w=$(ocamlc -where); echo $w; case $w in '"$R"'/B/*) true;; *) false;; esac'
echo 'let () = print_endline "hello"' > hello.ml
check "bytecode hello" sh -c 'ocamlc -o hello.byte hello.ml && ./hello.byte'
check "native hello" sh -c 'ocamlopt -o hello.opt hello.ml && ./hello.opt'
echo 'let () = Printf.printf "pid>0: %b\n" (Unix.getpid () > 0)' > u.ml
check "unix bytecode" sh -c 'ocamlc -I +unix unix.cma -o u.byte u.ml && ./u.byte'
check "unix native" sh -c 'ocamlopt -I +unix unix.cmxa -o u.opt u.ml && ./u.opt'
check "toplevel" sh -c 'echo "print_endline (string_of_int (40 + 2));;" | ocaml -stdin'
echo 'let () = print_endline "plugin loaded"' > plugin.ml
echo 'let () = Dynlink.loadfile (Dynlink.adapt_filename "plugin.cmo")' > main.ml
check "native dynlink" sh -c 'ocamlopt -shared -o plugin.cmxs plugin.ml && ocamlopt -I +dynlink dynlink.cmxa -o main.opt main.ml && ./main.opt'
check "ocamlc.byte" ocamlc.byte -version
check "ocamldep.byte" ocamldep.byte -version
check "ocamldebug/ocamldoc present" sh -c 'ocamldoc -version && test -x "$(command -v ocamldebug)"'
check "-custom unix" sh -c 'ocamlc -custom -I +unix unix.cma -o uc u.ml && ./uc'
check "-output-complete-exe" sh -c 'ocamlc -output-complete-exe -o hx hello.ml && ./hx'
