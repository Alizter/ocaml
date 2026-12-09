#!/usr/bin/env bash
# Dune package-management test of the +dune compilers with real packages:
# lock a project using yojson, cmdliner, fmt (built with topkg/ocamlfind)
# and ppx_deriving (a ppx), build and run it, then build a copy in another
# directory with the first moved away so the compiler and packages come from
# the dune cache.
set -u
S=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad
DUNE=${DUNE:-/home/ali/dune2/_build/install/default/bin/dune}
export XDG_CACHE_HOME=$S/xdg-cache
for v in "$@"; do
  a=$S/e2e-pkg/$v/a b=$S/e2e-pkg/$v/b log=$S/e2e-pkg/$v.log
  rm -rf "$S/e2e-pkg/$v" && mkdir -p "$a"
  cat > "$a/dune-project" <<EOF
(lang dune 3.20)
(package
 (name t)
 (allow_empty)
 (depends (ocaml (= $v)) yojson cmdliner fmt ppx_deriving))
EOF
  cat > "$a/dune-workspace" <<EOF
(lang dune 3.20)
(repository (name local-overlays) (url file://$S/overlays))
(lock_dir
 (repositories local-overlays upstream)
 (solve_for_platforms ((arch x86_64) (os linux))))
EOF
  cat > "$a/dune" <<'EOF'
(executable
 (name main)
 (modes exe byte)
 (libraries yojson cmdliner fmt)
 (preprocess (pps ppx_deriving.show)))
EOF
  cat > "$a/main.ml" <<'EOF'
type point = { x : int; y : int } [@@deriving show]

let run where =
  let json = `Assoc [ ("ocaml", `String Sys.ocaml_version); ("where", `String where) ] in
  Fmt.pr "%s %s@." (Yojson.Safe.to_string json) (show_point { x = 1; y = 2 })

let () =
  let open Cmdliner in
  let where = Arg.(value & pos 0 string "?" & info []) in
  exit (Cmd.eval (Cmd.v (Cmd.info "main") Term.(const run $ where)))
EOF
  (
    cd "$a" &&
    "$DUNE" pkg lock > "$log" 2>&1 &&
    grep -E "^- (ocaml|ocaml-base-compiler|ocaml-compiler|yojson|cmdliner|fmt|ppxlib|ppx_deriving)\." "$log" | tr '\n' ' ' &&
    echo &&
    "$DUNE" build ./main.exe ./main.bc >> "$log" 2>&1 &&
    ./_build/default/main.exe A-native && ./_build/default/main.bc A-byte
  ) || { echo "$v: FAIL in first project (see $log)"; grep -m3 -E 'Error|error' "$log"; continue; }
  mkdir -p "$b" && cp -r "$a/dune-project" "$a/dune-workspace" "$a/dune" "$a/main.ml" "$a/dune.lock" "$b/"
  mv "$a" "$a.moved"
  (
    cd "$b" &&
    "$DUNE" build ./main.exe ./main.bc >> "$log" 2>&1 &&
    ./_build/default/main.exe B-native &&
    { ./_build/default/main.bc B-byte-direct 2>&1 | tail -1 | sed 's/^/  /'; true; } &&
    "$DUNE" exec ./main.bc -- B-byte-dune-exec 2>> "$log"
  ) && echo "$v: OK" || { echo "$v: FAIL after cache restore (see $log)"; grep -m3 -E 'Error|error' "$log"; }
  rm -rf "$a.moved"
done
