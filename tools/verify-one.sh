#!/bin/sh
# usage: verify-one.sh VERSION [CC] [EXTRA_CONFIGURE]
# Runs verify.sh on the overlays checkout and prints a labelled summary.
S=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad
v=$1 cc=$2 ex=$3
d=verify-final; [ -n "$ex" ] && d=verify-final-extra
out=$(CC="$cc" EXTRA_CONFIGURE="$ex" JOBS=6 CLEAN=1 VERIFY_DIR=$d \
  sh $S/tools/verify.sh $S/overlays "$v" 2>&1 | tail -12) || out="$out
BUILD FAILED"
printf '== %s %s %s\n%s\n' "$v" "${cc:+(CC=$cc)}" "$ex" "$out"
