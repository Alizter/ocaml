#!/usr/bin/env bash
# verify.sh VERSION : move the installed prefix A to B and exercise it
S=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad
A=$S/agent-414a
v=$1; BD=$A/build-$v
rm -rf $BD/B; mv $BD/A $BD/B
B=$BD/B; export PATH=$B/bin:$PATH
unset OCAMLLIB CAMLLIB CAML_LD_LIBRARY_PATH OCAMLPARAM
T=$BD/t; rm -rf $T; mkdir -p $T; cd $T
chk() { local name=$1; shift; if out=$("$@" 2>&1); then echo "PASS $name: $(echo "$out" | tail -1)"; else echo "FAIL $name: $out"; fi; }
chk which-ocamlc sh -c 'command -v ocamlc'
chk version ocamlc -version
chk where sh -c 'w=$(ocamlc -where); echo $w; case $w in '"$B"'/*) ;; *) exit 1;; esac'
chk where-opt sh -c 'w=$(ocamlopt -where); echo $w; case $w in '"$B"'/*) ;; *) exit 1;; esac'
echo 'let () = print_endline "hello"' > hello.ml
chk byte-hello sh -c 'ocamlc hello.ml -o hello.byte && ./hello.byte'
chk native-hello sh -c 'ocamlopt hello.ml -o hello.opt && ./hello.opt'
echo 'let () = Printf.printf "pid>0=%b host=%b\n" (Unix.getpid () > 0) (Unix.gethostname () <> "")' > u.ml
chk byte-unix sh -c 'ocamlc -I +unix unix.cma u.ml -o u.byte && ./u.byte'
chk native-unix sh -c 'ocamlopt -I +unix unix.cmxa u.ml -o u.opt && ./u.opt'
chk ld.conf sh -c 'cat $(ocamlc -where)/ld.conf | tr "\n" " "'
chk toplevel sh -c 'echo "let x = 6*7 in Printf.printf \"top=%d\n\" x;;" | ocaml -noprompt'
chk toplevel-unix sh -c 'echo "Printf.printf \"pid>0=%b\n\" (Unix.getpid () > 0);;" | ocaml -noprompt unix.cma'
echo 'let () = print_endline "plugin loaded"' > plug.ml
echo 'let () = Dynlink.loadfile (Dynlink.adapt_filename "plug.cmo"); print_endline "main done"' > dl.ml
chk native-dynlink sh -c 'ocamlopt -shared plug.ml -o plug.cmxs && ocamlopt -I +dynlink dynlink.cmxa dl.ml -o dl.opt && ./dl.opt'
chk custom-byte sh -c 'ocamlc -custom hello.ml -o hello.custom && ./hello.custom'
chk no-A-paths sh -c '! grep -rl "'"$BD"'/A" $B/lib/ocaml/ld.conf $B/lib/ocaml/Makefile.config 2>/dev/null'
chk byte-tool sh -c 'ocamlc.byte -version && ocamlobjinfo.byte hello.byte >/dev/null && echo ok'
chk runtime-id sh -c 'sed -n 2p $(command -v ocaml); ls '"$B"'/bin | grep "ocamlrun-"'
