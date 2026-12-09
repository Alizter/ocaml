"""Build the source commit of each relocatable-X.Y.Z branch (before bootstrap).

Usage: python3 -I mktrees2.py OCAML_CLONE CACHE FORWARD_PACKAGES_ROOT VERSION...

Like mktrees.py, plus the review fixes:
- the series' tools/opam (INSTALL_MODE=opam/clone) and test tooling
  (testsuite/tools, testsuite/in_prefix, testsuite/Makefile) are included;
- 5.1.0: AC_SUBST([zstd_libs]) as in 5.1.1, so utils/config.generated.ml.in's
  @zstd_libs@ is substituted;
- commit messages mention alt-signal-stack (4.11, 4.12) and the 4.14.0-4.14.2
  aclocal.m4 resolution.
Creates refs/relocatable-src/X.Y.Z (the bootstrap commit goes on top).
"""

import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import backwards  # noqa: E402

run = backwards.run
EXTRA_SERIES_PATHS = ["tools/opam", "testsuite/tools", "testsuite/in_prefix",
                      "testsuite/Makefile", "testsuite/lib",
                      ":!testsuite/tools/toolchain.ml.in"]


def fix_zstd_libs(wt):
    path = os.path.join(wt, "configure.ac")
    ac = open(path).read()
    if "AC_SUBST([zstd_libs])" in ac:
        sys.exit("5.1.0: zstd_libs already substituted?")
    ac, n1 = re.subn(r"(?m)^AC_SUBST\(\[oc_ldflags\]\)\n",
                     "AC_SUBST([oc_ldflags])\nAC_SUBST([zstd_libs])\n", ac, count=1)
    ac, n2 = re.subn(r'(?m)^zstd_status=""\n', 'zstd_libs=""\nzstd_status=""\n', ac,
                     count=1)
    if n1 != 1 or n2 != 1:
        sys.exit("5.1.0: could not place the zstd_libs fix")
    open(path, "w").write(ac)


def notes(version, mm, upstream_patches=()):
    n = []
    if mm in [(4, 8), (4, 9), (4, 10)]:
        n.append("It also includes the patches opam-repository applied to this "
                 "release: " + ", ".join(upstream_patches) + ".")
    if mm in [(4, 11), (4, 12)]:
        n.append("It also includes upstream's alt-signal-stack fix (dd28ac0cf), "
                 "which opam-repository\napplies to this release and the series "
                 "needs to apply.")
    if version in ["4.14.0", "4.14.1", "4.14.2"]:
        n.append("configure.ac, utils/Makefile and utils/config.mlp take the series "
                 "without #13210 (ar\nresponse files); aclocal.m4 takes the "
                 "series' appended macros without\nOCAML_CHECK_DECL_MACOS, plus "
                 "build-aux/ax_check_compile_flag.m4 (#15071), which\nthe series' "
                 "configure.ac uses.")
    if version == "5.1.0":
        n.append("configure.ac substitutes zstd_libs (as 5.1.1 does), which the "
                 "series' config.generated.ml.in\nuses; runtime/extern.c gains a "
                 "caml_zstd_initialize stub for the series' boot compiler.")
    return "\n\n".join(n)


def build(ocaml, cache, root, version):
    rel = None
    for p in ["ocaml-base-compiler", "ocaml-compiler"]:
        d = os.path.join(root, "packages", p, f"{p}.{version}+dune")
        if os.path.exists(os.path.join(d, "files", "relocatable.patch")):
            rel = d
    opam = open(os.path.join(rel, "opam")).read()
    tip = re.search(r"dra27/ocaml/([0-9a-f]{40})/boot/ocamlc", opam).group(1)
    minor = version.rsplit(".", 1)[0]
    mb = run("git", "-C", ocaml, "merge-base", f"upstream/{minor}", tip).decode().strip()
    patches = re.findall(r'"([^"]+)"',
                         re.search(r"(?m)^patches: \[([^\]]*)\]", opam).group(1))
    wt = os.path.join(cache, "work", f"tree2-{version}")
    if os.path.exists(wt):
        run("git", "-C", ocaml, "worktree", "remove", "--force", wt)
    run("git", "-C", ocaml, "worktree", "add", "--detach", wt, version)
    mm = tuple(map(int, version.split(".")[:2]))
    regen = (5, 0) <= mm <= (5, 3)
    if regen:
        backwards.autogen(wt)
        if run("git", "status", "--porcelain", cwd=wt).strip():
            sys.exit(f"{version}: autogen does not reproduce the release configure")
    for p in patches:
        local = os.path.join(rel, "files", p)
        src = local if os.path.exists(local) else backwards.fetch(
            backwards.extra_source_url(opam, p), cache)
        run("patch", "-p1", "-s", "--no-backup-if-mismatch", "-i", src, cwd=wt)
    run("git", "add", "-A", "-f", cwd=wt)
    extra = run("git", "-C", ocaml, "diff", "--binary", mb, tip, "--",
                *EXTRA_SERIES_PATHS)
    r = subprocess.run(["git", "apply", "--3way", "--index"], cwd=wt, input=extra,
                       capture_output=True)
    if r.returncode != 0:
        sys.exit(f"{version}: series test tooling does not apply:\n{r.stderr.decode()}")
    if version == "5.1.0":
        fix_zstd_libs(wt)
    if regen:
        backwards.autogen(wt)
    for f in ["ocamlc", "ocamllex"]:
        open(os.path.join(wt, "boot", f), "wb").write(
            run("git", "-C", ocaml, "show", f"{tip}:boot/{f}"))
    stray = run("git", "status", "--porcelain", "--untracked-files=all", "--",
                "*.orig", "*.rej", "*~", cwd=wt).decode()
    if stray.strip():
        sys.exit(f"{version}: stray files:\n{stray}")
    run("git", "add", "-A", "-f", cwd=wt)
    tree = run("git", "write-tree", cwd=wt).decode().strip()
    parent = run("git", "-C", ocaml, "rev-parse", f"{version}^{{commit}}").decode().strip()
    msg = (f"Relocatable OCaml {version}\n\n"
           f"OCaml {version} with David Allsopp's Relocatable OCaml series\n"
           f"(https://github.com/dra27/relocatable) from dra27/ocaml {tip}\n"
           f"merged onto the release, for ocaml-dune/opam-overlays#13. The release keeps "
           f"its version\nstring; configure is regenerated with the release's "
           f"autoconf. CI, the manual, Changes\nand the series' test changes under "
           f"testsuite/tests are left as in the release.\n\n"
           f"boot/ocamlc and boot/ocamllex here are the series' (a development "
           f"build); the next\ncommit replaces them with ones bootstrapped from "
           f"this tree.\n")
    extra_notes = notes(version, mm, [p for p in patches if p != "relocatable.patch"])
    if extra_notes:
        msg += "\n" + extra_notes + "\n"
    env = dict(os.environ, GIT_AUTHOR_DATE="2026-12-08T12:00:00Z",
               GIT_COMMITTER_DATE="2026-12-08T12:00:00Z")
    commit = subprocess.run(["git", "-C", ocaml, "commit-tree", tree, "-p", parent],
                            input=msg.encode(), capture_output=True, env=env,
                            check=True).stdout.decode().strip()
    run("git", "-C", ocaml, "update-ref", f"refs/relocatable-src/{version}", commit)
    run("git", "-C", ocaml, "worktree", "remove", "--force", wt)
    print(f"{version}: source commit {commit[:10]}")


ocaml, cache, root, *versions = sys.argv[1:]
for v in versions:
    build(ocaml, cache, root, v)
