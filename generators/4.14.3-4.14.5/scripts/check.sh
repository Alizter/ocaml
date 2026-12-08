#!/bin/sh
# usage: check.sh VERSION  (run after verify.sh)
v=$1
A=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad/agent-414b
V=$A/verify/$v; B=$V/B
export PATH=$B/bin:/usr/bin:/run/current-system/sw/bin:$(dirname $(command -v gcc)):$(dirname $(command -v as))
unset OCAMLLIB CAMLLIB CAML_LD_LIBRARY_PATH OCAMLPARAM
cd $V/t
ck() { name=$1; shift; out=$("$@" 2>&1); rc=$?; if [ $rc = 0 ]; then echo "PASS $name: $out"; else echo "FAIL $name (rc=$rc): $out"; fi; }
ck which which ocamlc
ck version ocamlc -version
w=$(ocamlc -where); case $w in $B/*) echo "PASS where: $w";; *) echo "FAIL where: $w";; esac
echo 'let () = print_endline "hello"' > hello.ml
ck byte-hello sh -c 'ocamlc hello.ml -o hb && ./hb'
ck native-hello sh -c 'ocamlopt hello.ml -o hn && ./hn'
echo 'let () = print_endline (Unix.gethostname () |> String.length |> string_of_int); Printf.printf "pid>0=%b\n" (Unix.getpid () > 0)' > u.ml
ck unix-byte sh -c 'ocamlc unix.cma u.ml -o ub && ./ub && ocamlrun ./ub'
ck unix-native sh -c 'ocamlopt unix.cmxa u.ml -o un && ./un'
ck toplevel sh -c 'printf "#load \"unix.cma\";;\nlet x = 6 * 7;;\nprint_endline (string_of_int x);;\nPrintf.printf \"%%b\\n\" (Unix.getpid () > 0);;\n" | ocaml -noprompt'
echo 'let () = print_endline "plugin loaded"' > plugin.ml
echo 'let () = Dynlink.loadfile (Dynlink.adapt_filename "plugin.cmo")' > main.ml
ck dynlink-native sh -c 'ocamlopt -shared plugin.ml -o plugin.cmxs && ocamlfind_dummy=1 ocamlopt -I +dynlink dynlink.cmxa main.ml -o dn && ./dn'
grep -q "$V/A" $B/lib/ocaml/ld.conf && echo "NOTE ld.conf mentions old prefix" || echo "PASS ld.conf: $(tr '\n' ' ' < $B/lib/ocaml/ld.conf)"
