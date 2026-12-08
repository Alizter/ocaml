#!/bin/bash
# Usage: verify.sh VERSION
set -u
S=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad
V=$1
TIP=6d5d0159004186d49ae357334cc37fe465745cd5
P=$S/agent-54/packages/ocaml-compiler/ocaml-compiler.$V+dune
W=$S/agent-54/build/$V${BOOT:+-boot}
rm -rf $W; mkdir -p $W/src
H=$(printf %s "https://github.com/ocaml/ocaml/releases/download/$V/ocaml-$V.tar.gz" | sha256sum | cut -d' ' -f1)
tar xzf $S/agent-54/cache/$H -C $W/src --strip-components=1 || exit 1
cd $W/src
patch -p1 -s -i $P/files/relocatable.patch || { echo "PATCH FAIL"; exit 1; }
for f in ocamlc ocamllex; do
  git -C $S/ocaml show $TIP:boot/$f > boot/$f
  want=$(grep -A3 "extra-source \"boot/$f\"" $P/opam | grep -o 'sha256=[0-9a-f]*' | cut -d= -f2)
  [ "$(sha256sum < boot/$f | cut -d' ' -f1)" = "$want" ] || { echo "boot/$f checksum mismatch"; exit 1; }
done
A=$W/A; B=$W/B
./configure --prefix=$A --with-relative-libdir=../lib/ocaml --enable-runtime-search \
  --enable-runtime-search-target=fallback --docdir=$A/doc/ocaml -C \
  --disable-warn-error > $W/configure.log 2>&1 || { echo "CONFIGURE FAIL"; tail -n 20 $W/configure.log; exit 1; }
if [ "${BOOT:-}" = 1 ]; then { make -j16 core && make -j16 bootstrap; } > $W/coreboot.log 2>&1 || { echo "COREBOOT FAIL"; tail -n 40 $W/coreboot.log; exit 1; }; fi
make -j16 > $W/make.log 2>&1 || { echo "MAKE FAIL"; tail -n 40 $W/make.log; exit 1; }
make install > $W/install.log 2>&1 || { echo "INSTALL FAIL"; tail -n 20 $W/install.log; exit 1; }
mv $A $B
export PATH=$B/bin:$PATH
unset OCAMLLIB CAMLLIB CAML_LD_LIBRARY_PATH OCAMLPARAM
T=$W/t; mkdir -p $T; cd $T
chk() { local name=$1; shift; if out=$("$@" 2>&1); then echo "PASS $name: $(echo "$out" | head -n 3 | tr '\n' '|')"; else echo "FAIL $name: $out"; fi; }
chk which which ocamlc
chk version ocamlc -version
chk where sh -c 'w=$(ocamlc -where); echo $w; case $w in '"$B"'/*) ;; *) exit 1;; esac'
echo 'let () = print_endline "hello"' > hello.ml
chk byte-hello sh -c 'ocamlc -o hb hello.ml && ./hb'
chk native-hello sh -c 'ocamlopt -o hn hello.ml && ./hn'
echo 'let () = Printf.printf "pid>0: %b\n" (Unix.getpid () > 0)' > u.ml
chk unix-byte sh -c 'ocamlc -I +unix unix.cma -o ub u.ml && ./ub'
chk unix-byte-nocustom-stubs sh -c 'ocamlrun ./ub'
chk unix-native sh -c 'ocamlopt -I +unix unix.cmxa -o un u.ml && ./un'
chk toplevel sh -c 'printf "print_int (1+2);;
print_endline (string_of_bool (Unix.getpid () > 0));;
" | ocaml -noprompt -I +unix unix.cma'
echo 'let () = print_endline "plugin loaded"' > plug.ml
echo 'let () = Dynlink.loadfile (Dynlink.adapt_filename "plug.cmo")' > dl.ml
chk dynlink-native sh -c 'ocamlopt -shared -o plug.cmxs plug.ml && ocamlopt -I +dynlink dynlink.cmxa -o dl dl.ml && ./dl'
chk dynlink-byte sh -c 'ocamlc -c plug.ml && ocamlc -I +dynlink dynlink.cma -o dlb dl.ml && ./dlb'
chk ld.conf cat $B/lib/ocaml/ld.conf
chk no-A-in-tree sh -c '! grep -rlI --exclude-dir=doc --exclude=Makefile.config -- "'"$A"'" '"$B"' | head -n 5 | grep .'
chk ocamlc.byte ocamlc.byte -version
