#!/bin/sh
# cmpchg.sh WT RELEASE CANDIDATE FILE... : compare +/- lines of series vs port
S=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad
wt=$1; rel=$2; c=$3; shift 3
mb=$(git -C $S/ocaml merge-base upstream/4.14 $c)
for f in "$@"; do
  echo "=== $f  (< series only, > port only)"
  diff <(git -C $S/ocaml diff -U0 $mb $c -- $f | grep '^[+-][^+-]' | sort) \
       <(git -C $wt diff -U0 $rel -- $f | grep '^[+-][^+-]' | sort)
done
