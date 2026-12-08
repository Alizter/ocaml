#!/usr/bin/env bash
# End-to-end check of relocatable +dune compilers through dune package
# management: lock, build, then reuse the cached compiler from another path.
set -u
S=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad
DUNE=/home/ali/dune2/_build/install/default/bin/dune
export XDG_CACHE_HOME=$S/xdg-cache

for v in "$@"; do
  a=$S/e2e/$v/a b=$S/e2e/$v/b
  rm -rf "$S/e2e/$v" && mkdir -p "$a"
  cat > "$a/dune-project" <<EOF
(lang dune 3.20)
(package (name hello) (allow_empty) (depends (ocaml (= $v))))
EOF
  cat > "$a/dune-workspace" <<EOF
(lang dune 3.20)
(repository (name local-overlays) (url file://$S/overlays))
(lock_dir
 (repositories local-overlays upstream)
 (solve_for_platforms ((arch x86_64) (os linux))))
EOF
  echo '(executable (name hello) (modes exe byte) (libraries unix))' > "$a/dune"
  echo 'let () = print_endline ("A " ^ Sys.ocaml_version ^ " " ^ string_of_bool (Unix.getpid () > 0))' > "$a/hello.ml"
  log=$S/e2e/$v.log
  (
    cd "$a" &&
    "$DUNE" pkg lock > "$log" 2>&1 &&
    grep -q "ocaml-base-compiler.$v+dune" "$log" &&
    "$DUNE" build ./hello.exe ./hello.bc >> "$log" 2>&1 &&
    ./_build/default/hello.exe && ./_build/default/hello.bc
  ) || { echo "$v: FAIL (see $log)"; continue; }
  mkdir -p "$b" && cp -r "$a/dune-project" "$a/dune-workspace" "$a/dune" "$a/dune.lock" "$b/"
  echo 'let () = print_endline ("B " ^ Sys.ocaml_version ^ " " ^ string_of_bool (Unix.getpid () > 0))' > "$b/hello.ml"
  mv "$a" "$a.moved"
  (
    cd "$b" &&
    "$DUNE" build ./hello.exe ./hello.bc >> "$log" 2>&1 &&
    ./_build/default/hello.exe && ./_build/default/hello.bc &&
    case "$(_build/_private/default/.pkg/ocaml-base-compiler/target/bin/ocamlc -where 2>/dev/null ||
            _build/_private/default/.pkg/ocaml-compiler/target/bin/ocamlc -where)" in
      "$b"/*) true ;;
      *) false ;;
    esac
  ) && echo "$v: OK" || echo "$v: FAIL after cache restore (see $log)"
  rm -rf "$a.moved"
done
