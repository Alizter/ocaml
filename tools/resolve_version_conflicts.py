"""Resolve version-only merge conflicts left by applying the relocatable
series onto an OCaml release tag.

For every conflict, keep the release's side ("ours") so the version string is
unchanged, then append the lines from the relocatable side that introduce
OCAML__RELEASE_NUMBER / OCAML_RELEASE_NUMBER (with the blank line that
autoconf emits before a define, if present). Any conflict whose relocatable
side carries other non-version content aborts, so it is fixed by hand.
"""

import re
import sys

VERSIONISH = re.compile(
    r"VERSION|version|Configuration of OCaml|configures OCaml|OCaml configure"
    r"|OCaml config\.status|created by OCaml|extended by OCaml|Autoconf"
    r"|RELEASE_EXTRA|relocatable|for officially-released|^\s*#?\s*$"
)


def resolve(path):
    lines = open(path).read().split("\n")
    out = []
    i = 0
    while i < len(lines):
        if not lines[i].startswith("<<<<<<< "):
            out.append(lines[i])
            i += 1
            continue
        j = lines.index("=======", i)
        k = next(n for n in range(j, len(lines)) if lines[n].startswith(">>>>>>> "))
        ours, theirs = lines[i + 1 : j], lines[j + 1 : k]
        out.extend(ours)
        for n, line in enumerate(theirs):
            if "RELEASE_NUMBER" in line:
                if n > 0 and theirs[n - 1] == "" and out and out[-1] != "":
                    out.append("")
                out.append(line)
            elif not VERSIONISH.search(line):
                sys.exit(f"{path}:{i + 1}: unexpected content in conflict: {line!r}")
        i = k + 1
    open(path, "w").write("\n".join(out))


for p in sys.argv[1:]:
    resolve(p)
