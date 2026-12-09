#!/usr/bin/env bash
# Usage: verify.sh VERSION
# Builds the package as its opam file does, from the release tarball, then
# moves the prefix and exercises it. Logs go to logs/<version>/.
set -u
S=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad
R=$S/agent-408
V=$1
TIP=a3a10ef50cc3a44a2a5bcaa5c828b99043c0a6c8
GCC=${GCC:-/nix/store/jxbsfvviq2yq6xc17skmsy53z7r3bqhh-gcc-wrapper-14.4.0/bin/gcc}
P=$R/packages/ocaml-base-compiler/ocaml-base-compiler.$V+dune
W=$R/build/$V; L=$R/logs/$V
rm -rf $W; mkdir -p $W/src $L
cached() { printf %s "$1" | sha256sum | cut -d' ' -f1; }
url=$(grep -A1 '^url {' $P/opam | grep -o 'https[^"]*')
tar xzf $R/cache/$(cached "$url") -C $W/src --strip-components=1 || exit 1
cd $W/src
for p in $(grep '^patches:' $P/opam | grep -o '"[^"]*"' | tr -d '"'); do
  if [ -e $P/files/$p ]; then f=$P/files/$p
  else
    u=$(grep -A3 "^extra-source \"$p\"" $P/opam | grep -o 'https[^"]*')
    f=$R/cache/$(cached "$u")
  fi
  patch -p1 -s -i $f || { echo "PATCH FAIL $p"; exit 1; }
done
for f in ocamlc ocamllex; do
  git -C $S/ocaml show $TIP:boot/$f > boot/$f
  want=$(grep -A4 "extra-source \"boot/$f\"" $P/opam | grep -o 'sha256=[0-9a-f]*' | cut -d= -f2)
  [ "$(sha256sum < boot/$f | cut -d' ' -f1)" = "$want" ] || { echo "boot/$f checksum mismatch"; exit 1; }
done
A=$W/A; B=$W/B
step() { local n=$1; shift; "$@" > $L/$n.log 2>&1 || { echo "FAIL $n"; tail -n 40 $L/$n.log; exit 1; }; echo "ok $n"; }
step configure ./configure --prefix=$A --with-relative-libdir=../lib/ocaml \
  --enable-runtime-search --enable-runtime-search-target=fallback -C CC=$GCC
step core make -j6 core
step coreboot make -j6 coreboot
step world make -j6 world
step world.opt make -j6 world.opt
step install make install
mv $A $B
export PATH=$B/bin:$PATH
unset OCAMLLIB CAMLLIB CAML_LD_LIBRARY_PATH OCAMLPARAM
T=$W/t; mkdir -p $T; cd $T
chk() { local name=$1; shift; if out=$("$@" 2>&1); then echo "PASS $name: $(echo "$out" | head -n 3 | tr '\n' '|')"; else echo "FAIL $name: $out"; fi; }
chk which sh -c 'command -v ocamlc'
chk version sh -c 'v=$(ocamlc -version); echo $v; [ "$v" = '"$V"' ]'
chk where sh -c 'w=$(ocamlc -where); echo $w; case $w in '"$B"'/*) ;; *) exit 1;; esac'
chk where-opt sh -c 'w=$(ocamlopt -where); echo $w; case $w in '"$B"'/*) ;; *) exit 1;; esac'
echo 'let () = print_endline "hello"' > hello.ml
chk byte-hello sh -c 'ocamlc -o hb hello.ml && ./hb'
chk native-hello sh -c 'ocamlopt -o hn hello.ml && ./hn'
echo 'let () = Printf.printf "pid>0: %b\n" (Unix.getpid () > 0)' > u.ml
chk unix-byte sh -c 'ocamlc unix.cma -o ub u.ml && ./ub'
chk unix-byte-ocamlrun sh -c 'ocamlrun ./ub'
chk unix-native sh -c 'ocamlopt unix.cmxa -o un u.ml && ./un'
chk ld.conf sh -c 'cat '"$B"'/lib/ocaml/ld.conf | tr "\n" " "'
chk toplevel sh -c 'printf "print_int (6*7);;\nprint_newline ();;\n" | ocaml -noprompt | grep "^42"'
chk toplevel-unix sh -c 'echo "Printf.printf \"pid>0=%b\n\" (Unix.getpid () > 0);;" | ocaml -noprompt unix.cma | grep "pid>0=true"'
chk ocamlc.byte sh -c 'v=$(ocamlc.byte -version); echo $v; [ "$v" = '"$V"' ]'
echo 'let () = print_endline "plugin loaded"' > plug.ml
echo 'let () = Dynlink.loadfile (Dynlink.adapt_filename "plug.cmo"); print_endline "main done"' > dl.ml
chk dynlink-native sh -c 'ocamlopt -shared -o plug.cmxs plug.ml && ocamlopt dynlink.cmxa -o dl dl.ml && ./dl'
chk dynlink-byte sh -c 'ocamlc -c plug.ml && ocamlc dynlink.cma -o dlb dl.ml && ./dlb'
chk custom-byte sh -c 'ocamlc -custom -o hc hello.ml && ./hc'
chk header-runtime sh -c 'r=$(head -c 400 '"$B"'/bin/ocaml | strings | grep -o "ocamlrun-[A-Za-z0-9_.-]*" | head -n 1); echo "header names $r"; [ -n "$r" ] && [ -x '"$B"'/bin/$r ]'
chk runtimes sh -c 'ls '"$B"'/bin | grep ocamlrun | tr "\n" " "'
chk no-A-in-tree sh -c '! grep -rlI --exclude=Makefile.config -- "'"$A"'" '"$B"' | head -n 5 | grep .'
