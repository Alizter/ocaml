"""Point the +dune packages at the bootstrapped archives and drop re-bootstrap.

Usage: python3 -I use_bootstrapped.py OVERLAYS SUMS_FILE

The archives now carry boot/ bootstrapped from the release tree, so the opam
build no longer needs `make core` + `make coreboot`/`make bootstrap`.
"""

import os
import re
import sys

overlays, sums_file = sys.argv[1:]
sums = dict(line.split() for line in open(sums_file))
for v, sha in sorted(sums.items()):
    for p in ["ocaml-base-compiler", "ocaml-compiler"]:
        f = os.path.join(overlays, "packages", p, f"{p}.{v}+dune", "opam")
        if not os.path.exists(f):
            continue
        o = open(f).read()
        if f"relocatable-{v}/ocaml-{v}+dune.tar.gz" not in o:
            continue
        o, n = re.subn(r'(?m)^  checksum: "sha256=[0-9a-f]+"\n(?=\})',
                       f'  checksum: "sha256={sha}"\n', o, count=1)
        if n != 1:
            sys.exit(f"{f}: url checksum not found")
        o, n = re.subn(r'(?m)^\s*\[make "-j%\{jobs\}%" "(core|coreboot|bootstrap)"\]'
                       r'( \{[^}]*\})?\n', "", o)
        if n != 2:
            sys.exit(f"{f}: expected 2 re-bootstrap steps, found {n}")
        open(f, "w").write(o)
        print(f"{v}: {p}")
