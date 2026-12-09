#!/bin/sh
# usage: verify.sh PACKAGES_ROOT VERSION
# Plain-make build of a generated +dune package from the upstream tarball,
# following the opam file's build steps, then relocate and smoke-test.
set -e
R=$1 v=$2
S=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad
P=$R/packages/ocaml-base-compiler/ocaml-base-compiler.$v+dune
grep -q "^url {" $P/opam || P=$R/packages/ocaml-compiler/ocaml-compiler.$v+dune
[ "${VARIANT:-}" = 1 ] && P=$R/packages/ocaml-variants/ocaml-variants.$v+options+dune
url=$(sed -n '/^url {/,/^}/s/.*src: "\(.*\)"/\1/p' $P/opam)
tip=$(grep -o 'dra27/ocaml/[0-9a-f]*/boot/ocamlc' $P/opam | cut -d/ -f3)
tarball=$S/gencache/$(printf %s "$url" | sha256sum | cut -d' ' -f1)
V=$S/${VERIFY_DIR:-verify}/$v; rm -rf $V; mkdir -p $V/src $V/t
cd $V/src
tar xzf $tarball --strip-components=1
for p in $(sed -n 's/^patches: \[\(.*\)\]/\1/p' $P/opam | tr -d '"'); do
  if [ -f $P/files/$p ]; then patch -p1 -s < $P/files/$p
  else
    purl=$(sed -n "/extra-source \"$p\"/,/^}/s/.*src: *\"\(.*\)\"/\1/p" $P/opam)
    [ -n "$purl" ] || purl=$(sed -n "/extra-source \"$p\"/,/^}/{n;s/^ *\"\(.*\)\"/\1/p}" $P/opam | head -1)
    patch -p1 -s < $S/gencache/$(printf %s "$purl" | sha256sum | cut -d' ' -f1)
  fi
done
[ -n "$tip" ] && for f in ocamlc ocamllex; do git -C $S/ocaml show $tip:boot/$f > boot/$f; done
flags=$(sed -n '/^build:/,/^install/p' $P/opam | grep -oE '"--(with-relative-libdir=\.\./lib/ocaml|enable-runtime-search[^"]*)"' | tr -d '"' | tr '\n' ' ')
./configure --prefix=$V/A $flags $EXTRA_CONFIGURE ${CC:+"CC=$CC"} -C > $V/configure.log 2>&1
sed -n '/^build:/,/^install/p' $P/opam | grep -oE '^\s*\[make [^]]*\]' |
  sed -E "s/.*\[make ?//; s/\]\$//; s/-j%\{jobs\}%/-j${JOBS:-16}/; s/ ?\{[^}]*\}//g; s/\"//g" > $V/steps
while read -r t; do make $t >> $V/make.log 2>&1; done < $V/steps
make install > $V/install.log 2>&1
mv $V/A $V/B
B=$V/B
export PATH=$B/bin:$PATH
unset OCAMLLIB CAMLLIB CAML_LD_LIBRARY_PATH OCAMLPARAM
cd $V/t
ck() { name=$1; shift; if out=$("$@" 2>&1); then echo "PASS $name"; else echo "FAIL $name: $(echo "$out" | tail -3)"; fi; }
echo "$v: configure $flags; steps: $(tr '\n' ',' < $V/steps)"
ck version sh -c "test \"\$(ocamlc -version)\" = $v"
ck where sh -c "case \$(ocamlc -where) in $B/*) true;; *) false;; esac"
echo 'let () = print_endline "hello"' > hello.ml
ck byte-hello sh -c 'ocamlc hello.ml -o hb && ./hb'
ck native-hello sh -c 'ocamlopt hello.ml -o hn && ./hn'
echo 'let () = Printf.printf "%b\n" (Unix.getpid () > 0)' > u.ml
ck unix-byte sh -c 'ocamlc -I +unix unix.cma u.ml -o ub && ./ub && ocamlrun ./ub'
ck unix-native sh -c 'ocamlopt -I +unix unix.cmxa u.ml -o un && ./un'
ck toplevel sh -c 'printf "#directory \"+unix\";;\n#load \"unix.cma\";;\nprint_endline (string_of_int (6*7));;\n" | ocaml -noprompt | grep -q 42'
ck byte-tools sh -c 'ocamlc.byte -version && ocamldep.byte -version'
echo 'let () = print_endline "plugin"' > plugin.ml
echo 'let () = Dynlink.loadfile (Dynlink.adapt_filename "plugin.cmo")' > main.ml
ck dynlink-native sh -c 'ocamlopt -shared plugin.ml -o plugin.cmxs && ocamlopt -I +dynlink dynlink.cmxa main.ml -o dn && ./dn'
echo "  toplevel names: $(head -c 300 $B/bin/ocaml | strings | grep -m1 -o 'ocamlrun[-0-9a-z]*'); installed: $(ls $B/bin | grep -E '^ocamlrun-' | tr '\n' ' ')"
if [ "${CLEAN:-}" = 1 ]; then cd $S && rm -rf "$V"; fi
