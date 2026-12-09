#!/usr/bin/env bash
# Record of how resolutions/<version>/files were made. WT is a worktree of the
# release with the upstream patches, pre.patch (4.10.0) and the series applied
# with `git apply --3way --index`, i.e. the state gen.py stops at on a
# conflict (cache/work/a410-wt-<version>).
# Usage: mkres.sh VERSION WT
set -eu
A=$(cd "$(dirname "$0")/.." && pwd); v=$1; wt=$2
R=$A/resolutions/$v; F=$R/files
pick() { f=$1; shift; python3 -I "$A/bin/pick.py" "$wt/$f" "$F/$f" "$@"; }
# Series commit e8d0246121 (memprof rounding fix) rewrites a line which
# differs from the merge base only by a cast: take the series' line.
pick runtime/memprof.c theirs
[ "$v" = 4.10.0 ] || exit 0
# Keep the release's OPTCOMPFLAGS block (pre-#9165), add the series' flags.
pick Makefile "@$R/lit/Makefile.1"
# Keep the release's assembler choice (pre-#9437); only set the series'
# as_is_cc where the release already assembles with cc.
pick configure.ac "@$R/lit/configure.ac.1" ours
# No caml_do_exit after caml_startup_code: 4.10.0 does not link std_exit
# into -output-complete-exe (pre-#9495).
pick bytecomp/bytelink.ml ours
# No early return for embedded bytecode (the #9344 fix is not in 4.10.0).
pick runtime/backtrace_byt.c ours
# The series needs caml_byte_program_mode, which 4.10.0 lacks: take the
# series' declarations.
pick runtime/caml/startup.h theirs
