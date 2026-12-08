"""Write the conflicted (marker-laden) files for VERSION at COMMIT into
OUTDIR, using gen.py's merge procedure. Usage: conflicts.py OCAML UPSTREAM CACHE VERSION COMMIT OUTDIR"""
import os, sys, shutil, subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen
ocaml, upstream, cache, version, commit, out = sys.argv[1:]
minor = version.rsplit(".", 1)[0]
up_opam = gen.git(upstream, "show", f"HEAD:packages/ocaml-base-compiler/ocaml-base-compiler.{version}/opam").decode()
work = os.path.join(cache, "work"); os.makedirs(work, exist_ok=True)
gen.RESOLUTIONS = "/nonexistent"
tip = gen.git(ocaml, "rev-parse", commit).decode().strip()
try:
    gen.try_series(ocaml, version, cache, up_opam, work, minor, tip)
except gen.Conflict as e:
    print(e)
wt = os.path.join(work, f"agent-50-wt-{version}")
un = gen.run("git", "diff", "--name-only", "--diff-filter=U", cwd=wt).decode().split()
for f in un:
    d = os.path.join(out, f); os.makedirs(os.path.dirname(d), exist_ok=True)
    shutil.copyfile(os.path.join(wt, f), d)
    print(f)
