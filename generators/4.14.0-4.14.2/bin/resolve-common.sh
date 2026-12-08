#!/usr/bin/env sh
# resolve-common.sh WT : resolutions shared by 4.14.0-4.14.2 on top of the
# b6659f2fc8 series: drop #13210 (ar response files) and the #15071
# OCAML_CHECK_DECL_MACOS macro from conflict blocks, but pull in
# build-aux/ax_check_compile_flag.m4 (from #15071) because the series uses
# AX_CHECK_COMPILE_FLAG.
set -e
A=/tmp/nix-shell.8y74df/claude-1000/-home-ali-dune2/ac273ea4-de16-4da7-8723-273c3bacdbef/scratchpad/agent-414a
S=$(dirname $A)
cd $1
python3 -I $A/bin/takeblock.py aclocal.m4 NEVERMATCH_XYZ $A/bin/macos-block.txt
for f in configure.ac utils/Makefile utils/config.mlp; do
  python3 -I $A/bin/takeblock.py $f 'ar_supports_response_files|AR_SUPPORTS_RESPONSE_FILES' $A/bin/ar-block.txt
done
python3 -I - <<'PY'
s=open('aclocal.m4').read()
old="m4_include([build-aux/ax_pthread.m4])\n"
assert old in s and "ax_check_compile_flag" not in s
open('aclocal.m4','w').write(s.replace(old, old+"m4_include([build-aux/ax_check_compile_flag.m4])\n",1))
PY
git -C $S/ocaml show 742a0293d:build-aux/ax_check_compile_flag.m4 > build-aux/ax_check_compile_flag.m4
