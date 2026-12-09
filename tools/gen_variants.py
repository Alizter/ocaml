"""Generate ocaml-variants.X+options+dune from upstream's ocaml-variants.X+options.

Usage: python3 -I gen_variants.py UPSTREAM_OPAM_REPO OUT SUMS_FILE CACHE VERSION...

< 5.3: upstream's variant builds the compiler itself. Take its opam file, use
the relocatable-X archive (Alizter/ocaml release asset) as the source, drop
patches the archive already contains, keep the others after checking they
apply to the archive, and add the relocatable configure flags. Option flags
(--enable-flambda etc.) stay as upstream has them.
>= 5.3: upstream's variant is a thin package over ocaml-compiler {= X}; point
it at ocaml-compiler {= "X+dune"}.
"""

import hashlib
import os
import re
import subprocess
import sys
import urllib.request

upstream, out, sums_file, cache, *versions = sys.argv[1:]
sums = dict(line.split() for line in open(sums_file))
# Patches upstream applies that the relocatable-X archives already include.
IN_ARCHIVE = {"alt-signal-stack.patch"}


def git_show(path):
    return subprocess.run(["git", "-C", upstream, "show", f"HEAD:{path}"],
                          capture_output=True, check=True).stdout.decode()


def fetch(url):
    path = os.path.join(cache, hashlib.sha256(url.encode()).hexdigest())
    if not os.path.exists(path):
        urllib.request.urlretrieve(url, path + ".tmp")
        os.rename(path + ".tmp", path)
    return path


def flags(o):
    target = ("--enable-runtime-search-target"
              if "+dune" in o and False else "--enable-runtime-search-target=fallback")
    return target


def common(o, v):
    o = re.sub(r'(?m)^synopsis: .*$', f'synopsis: "Relocatable OCaml {v}, with options"', o, count=1)
    o = re.sub(r'(?ms)^maintainer: (\[.*?\]|"[^"]*")\n', 'maintainer: "Dune maintainers"\n', o)
    o = re.sub(r'(?m)^bug-reports: .*$',
               'bug-reports: "https://github.com/ocaml-dune/opam-overlays/issues"', o)
    o = re.sub(r'(?m)^conflicts: "relocatable"\n', "", o)
    o = re.sub(r'(?m)^\s*"relocatable"\n', "", o)
    o = re.sub(r'(?m)^conflicts: \[\s*\]\n', "", o)
    return o


def builder(v):
    o = git_show(f"packages/ocaml-variants/ocaml-variants.{v}+options/opam")
    base = open(os.path.join(out, "..", "base", f"{v}.opam")).read() if False else None
    o = common(o, v)
    url = (f"https://github.com/Alizter/ocaml/releases/download/"
           f"relocatable-{v}/ocaml-{v}+dune.tar.gz")
    o = re.sub(r'(?ms)^url \{.*?^\}\n',
               f'url {{\n  src: "{url}"\n  checksum: "sha256={sums[v]}"\n}}\n', o)
    pm = re.search(r"(?m)^patches: \[([^\]]*)\]\n", o)
    kept = []
    if pm:
        for p in re.findall(r'"([^"]+)"', pm.group(1)):
            if p in IN_ARCHIVE:
                o = re.sub(rf'(?ms)^extra-source "{re.escape(p)}" \{{.*?^\}}\n', "", o)
            else:
                kept.append(p)
        o = o.replace(pm.group(0),
                      f'patches: [{" ".join(chr(34) + p + chr(34) for p in kept)}]\n'
                      if kept else "")
    target = "--enable-runtime-search-target=fallback"
    if v.startswith("5.3"):
        target = "--enable-runtime-search-target"
    reloc = ('    "--with-relative-libdir=../lib/ocaml" {os != "win32"}\n'
             '    "--with-relative-libdir=..\\\\lib\\\\ocaml" {os = "win32"}\n'
             '    "--enable-runtime-search"\n'
             f'    "{target}"\n')
    o, n = re.subn(r'(?m)^(\s*)"--prefix=%\{prefix\}%"\n',
                   lambda m: m.group(0) + reloc, o)
    if n != 1:
        sys.exit(f"{v}: --prefix not found")
    o = re.sub(r'(?m)^synopsis: (.*)$', lambda m: m.group(0) + "\n" + (
        f'description: """\nOCaml {v} with the Relocatable OCaml series by David Allsopp\n'
        f'(https://github.com/dra27/relocatable) merged onto the release, with the\n'
        f'options selected by the ocaml-option-* packages. The source is branch\n'
        f'relocatable-{v} of https://github.com/Alizter/ocaml."""'), o, count=1)
    o = re.sub(r'(?ms)^description: """(?!\nOCaml ' + re.escape(v) + r' with).*?"""\n', "", o)
    # Kept patches must apply to the archive.
    if kept:
        d = os.path.join(cache, "work", f"variant-{v}")
        subprocess.run(["rm", "-rf", d], check=True)
        os.makedirs(d)
        subprocess.run(["tar", "xzf", os.path.join(os.path.dirname(sums_file), "archives2",
                                                   f"ocaml-{v}+dune.tar.gz"),
                        "-C", d, "--strip-components=1"], check=True)
        for p in kept:
            src = re.search(rf'(?ms)^extra-source "{re.escape(p)}" \{{\s*src:\s*"([^"]+)"', o).group(1)
            r = subprocess.run(["patch", "-p1", "-s", "--dry-run", "-i", fetch(src)], cwd=d,
                               capture_output=True)
            if r.returncode != 0:
                sys.exit(f"{v}: {p} does not apply to the archive:\n{r.stdout.decode()[-800:]}")
        subprocess.run(["rm", "-rf", d], check=True)
    return o, kept


def thin(v):
    o = common(git_show(f"packages/ocaml-variants/ocaml-variants.{v}+options/opam"), v)
    o, n = re.subn(rf'"ocaml-compiler" \{{= "{re.escape(v)}"\}}',
                   f'"ocaml-compiler" {{= "{v}+dune"}}', o)
    if n != 1:
        sys.exit(f"{v}: thin variant has no exact ocaml-compiler dep")
    return o, []


for v in versions:
    o, kept = (thin if tuple(map(int, v.split("."))) >= (5, 3, 0) else builder)(v)
    d = os.path.join(out, "packages", "ocaml-variants", f"ocaml-variants.{v}+options+dune")
    os.makedirs(d, exist_ok=True)
    open(os.path.join(d, "opam"), "w").write(o)
    print(f"{v}: {'thin' if not o.count('url {') else 'builder'}"
          + (f", keeps {' '.join(kept)}" if kept else ""))
