"""Point the +dune compiler packages at the relocatable-X.Y.Z release assets.

Usage: python3 -I use_archives.py OVERLAYS SUMS_FILE
SUMS_FILE lines: VERSION SHA256 (of ocaml-VERSION+dune.tar.gz).
"""

import os
import re
import shutil
import sys

overlays, sums_file = sys.argv[1:]
sums = dict(line.split() for line in open(sums_file))
for v, sha in sorted(sums.items()):
    for p in ["ocaml-base-compiler", "ocaml-compiler"]:
        d = os.path.join(overlays, "packages", p, f"{p}.{v}+dune")
        if not os.path.isdir(os.path.join(d, "files")):
            continue
        o = open(os.path.join(d, "opam")).read()
        url = (f"https://github.com/Alizter/ocaml/releases/download/"
               f"relocatable-{v}/ocaml-{v}+dune.tar.gz")
        o = re.sub(r'(?ms)^url \{.*?^\}\n',
                   f'url {{\n  src: "{url}"\n  checksum: "sha256={sha}"\n}}\n', o)
        o = re.sub(r'(?m)^patches: \[[^\]]*\]\n', "", o)
        o = re.sub(r'(?m)^\s*\[make "-C" "runtime" "depend"\]\n', "", o)
        o = re.sub(
            r'(?ms)^description: """.*?"""',
            f'description: """\nOCaml {v} with the Relocatable OCaml series by David '
            f'Allsopp\n(https://github.com/dra27/relocatable) merged onto the release. '
            f'The source is\nbranch relocatable-{v} of https://github.com/Alizter/ocaml; '
            f'`git diff {v}\nrelocatable-{v}` there shows the whole change."""', o, count=1)
        if "patches:" in o or "dra27/ocaml/archive" in o:
            sys.exit(f"{d}: leftover patch reference")
        open(os.path.join(d, "opam"), "w").write(o)
        shutil.rmtree(os.path.join(d, "files"))
        print(f"{v}: {p}")
