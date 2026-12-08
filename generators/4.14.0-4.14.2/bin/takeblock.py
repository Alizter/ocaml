# takeblock.py FILE DROP_REGEX : resolve every conflict block as "theirs"
# minus lines matching DROP_REGEX (and the comment/blank framing listed in
# DROP_BLOCK_TEXT). Prints what was dropped.
import re, sys
path, drop = sys.argv[1], re.compile(sys.argv[2])
drop_text = sys.argv[3] if len(sys.argv) > 3 else None
s = open(path).read()
if drop_text:
    t = open(drop_text).read()
    def sub(m):
        body = m.group(0)
        if t in body:
            print(f"dropped text block from {path}")
            body = body.replace(t, "", 1)
        return body
    s = re.sub(r"(?ms)^<<<<<<< .*?^>>>>>>> [^\n]*\n", sub, s)
lines, out, i = s.split("\n"), [], 0
while i < len(lines):
    if not lines[i].startswith("<<<<<<< "):
        out.append(lines[i]); i += 1; continue
    j = lines.index("=======", i)
    k = next(n for n in range(j, len(lines)) if lines[n].startswith(">>>>>>> "))
    ours, theirs = lines[i+1:j], lines[j+1:k]
    if ours:
        sys.exit(f"{path}:{i+1}: non-empty ours, resolve by hand")
    for l in theirs:
        if drop.search(l):
            print(f"dropped: {l}")
        else:
            out.append(l)
    i = k + 1
open(path, "w").write("\n".join(out))
