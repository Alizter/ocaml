#!/usr/bin/env sh
# mkwt.sh VERSION CANDIDATE : worktree at release tag with series 3-way applied
set -e
S=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad
A=$S/agent-414a
v=$1; c=$2
wt=$A/work/a414a-wt-$v
cd $S/ocaml
[ -e $wt ] && git worktree remove --force $wt
git worktree add -q --detach $wt $v
mb=$(git merge-base upstream/4.14 $c)
{ git diff --binary $mb $c -- . ':!.github' ':!tools/ci' ':!tools/opam' ':!appveyor.yml' ':!Changes' ':!.gitattributes' ':!.gitignore' ':!ocaml-variants.opam' ':!boot' ':!release-info' ':!manual' ':!testsuite' ':!runtime/Mangling.md' ':!flexdll'
  git diff --binary $mb $c -- testsuite/tools/toolchain.ml.in; } > $A/work/series-$c.diff
cd $wt; git apply --3way --index $A/work/series-$c.diff || true
git diff --name-only --diff-filter=U
