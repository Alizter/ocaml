"""Resolve conflict hunks in a file produced by `git apply --3way`.

Usage: python3 -I pick.py CONFLICTED RESOLVED CHOICE...

One CHOICE per conflict, in order: "ours" (the release's lines), "theirs"
(the series' lines), "ours+theirs", or "@FILE" (the literal contents of
FILE). Also writes RESOLVED.conflict-sha256, the hash of CONFLICTED, which
gen.py checks before using the resolution.
"""
import hashlib, os, sys

src, dst, *choices = sys.argv[1:]
data = open(src, "rb").read()
lines = data.decode().split("\n")
out, i, n = [], 0, 0
while i < len(lines):
    if not lines[i].startswith("<<<<<<< "):
        out.append(lines[i]); i += 1; continue
    j = lines.index("=======", i)
    k = next(x for x in range(j, len(lines)) if lines[x].startswith(">>>>>>> "))
    ours, theirs = lines[i + 1:j], lines[j + 1:k]
    c = choices[n]; n += 1
    if c == "ours": out += ours
    elif c == "theirs": out += theirs
    elif c == "ours+theirs": out += ours + theirs
    elif c.startswith("@"): out += open(c[1:]).read().rstrip("\n").split("\n")
    else: sys.exit(f"bad choice {c}")
    i = k + 1
if n != len(choices):
    sys.exit(f"{src}: {n} conflicts but {len(choices)} choices")
os.makedirs(os.path.dirname(dst), exist_ok=True)
open(dst, "w").write("\n".join(out))
open(dst + ".conflict-sha256", "w").write(hashlib.sha256(data).hexdigest() + "\n")
