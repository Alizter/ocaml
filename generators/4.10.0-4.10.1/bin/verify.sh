#!/usr/bin/env bash
# verify.sh VERSION: build the +dune package from tarball + patches with the
# opam file's steps, install to A, move to B, and check the moved compiler.
set -u
A410=$(cd "$(dirname "$0")/.." && pwd)
v=$1
GCC=${GCC:-/nix/store/jxbsfvviq2yq6xc17skmsy53z7r3bqhh-gcc-wrapper-14.4.0/bin/gcc}
R=$A410/build/$v; L=$A410/logs
rm -rf "$R"; mkdir -p "$R/t"
"$A410/bin/extract.sh" "$v" "$R/src" || { echo "extract: FAIL"; exit 1; }
cd "$R/src"
./configure --prefix="$R/A" --with-relative-libdir=../lib/ocaml --enable-runtime-search \
  --enable-runtime-search-target=fallback -C CC="$GCC" > "$L/configure-$v.log" 2>&1 \
  || { echo "configure: FAIL"; tail -20 "$L/configure-$v.log"; exit 1; }
grep -i "unrecognized options" "$L/configure-$v.log"
{ make -j6 core && make -j6 coreboot && make -j6 world && make -j6 world.opt; } > "$L/make-$v.log" 2>&1 \
  || { echo "make: FAIL"; tail -30 "$L/make-$v.log"; exit 1; }
make install > "$L/install-$v.log" 2>&1 || { echo "install: FAIL"; tail -30 "$L/install-$v.log"; exit 1; }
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
check "unix bytecode" sh -c 'ocamlc unix.cma -o u.byte u.ml && ./u.byte'
check "unix native" sh -c 'ocamlopt unix.cmxa -o u.opt u.ml && ./u.opt'
check "toplevel" sh -c 'echo "print_endline (string_of_int (40 + 2));;" | ocaml -stdin'
check "ocamlc.byte" ocamlc.byte -version
echo 'let () = print_endline "plugin loaded"' > plugin.ml
echo 'let () = Dynlink.loadfile (Dynlink.adapt_filename "plugin.cmo")' > main.ml
check "native dynlink" sh -c 'ocamlopt -shared -o plugin.cmxs plugin.ml && ocamlopt dynlink.cmxa -o main.opt main.ml && ./main.opt'
check "toplevel header names installed ocamlrun" sh -c 'r=$(head -c 200 "$0/ocaml" | sed -n "s/^r=.\(.*\).\$/\1/p"); echo "$r"; test -n "$r" && test -x "$0/$r"' "$R/B/bin"
check "-custom unix" sh -c 'ocamlc -custom unix.cma -o uc u.ml && ./uc'
check "-output-complete-exe" sh -c 'ocamlc -output-complete-exe -o hx hello.ml && ./hx'
