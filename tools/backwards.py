"""Convert forward-layout +dune compiler packages to the backwards layout.

Usage: python3 -I backwards.py OCAML_CLONE CACHE PACKAGE_DIR...

Forward layout: url = upstream release tarball, patches = upstream's own
patches + relocatable.patch, extra-source boot/ocamlc and boot/ocamllex from
a dra27/ocaml commit.

Backwards layout: url = GitHub archive of that dra27/ocaml commit (which
already contains the relocatable series and its bootstrapped boot/), and
relocatable.patch takes that tree to exactly the tree the forward layout
produces, for every path that takes part in the build.
"""

import hashlib
import os
import re
import subprocess
import sys
import urllib.request

EXCLUDE = [
    ".github", "tools/ci", "tools/opam", "appveyor.yml", "Changes",
    ".gitattributes", ".gitignore", "ocaml-variants.opam", "boot",
    "release-info", "manual", "testsuite", "runtime/Mangling.md", "flexdll",
    # Leave at the dra27 tip's version: none of these affects the build.
    # GNU platform-detection scripts; newer versions only recognise more hosts.
    "build-aux/config.sub", "build-aux/config.guess",
    # Only read by tools/autogen; configure itself is still patched.
    "configure.ac", "aclocal.m4", "build-aux/ocaml_version.m4",
    # Documentation, developer scripts, ocamltest (not built by releases) and
    # the dune build of the compiler.
    "*.adoc", "ocamltest", "dune", "tools/msvs-promote-path",
    "tools/check-typo", "tools/check-symbol-names", "tools/gdb-macros",
    "tools/sync_stdlib_docs",
    # Backup files left by patch.
    "*.orig", "*.rej",
]
# Releases whose runtime/.depend is regenerated at build time
# (make -C runtime depend reproduces the shipped file) instead of patched.
REGEN_RUNTIME_DEPEND = {"4.11.0", "4.11.1"}
# autoconf 2.71, to regenerate configure for 5.x releases whose merged
# configure kept the development runtime id (REGEN_RUNTIME_ID=1).
AUTOCONF_271 = os.environ.get("AUTOCONF_271")


def run(*args, cwd=None, input=None):
    r = subprocess.run(args, cwd=cwd, input=input, capture_output=True)
    if r.returncode != 0:
        sys.exit(f"{' '.join(args)} failed:\n{r.stdout.decode()[-2000:]}"
                 f"{r.stderr.decode()}")
    return r.stdout


def fetch(url, cache):
    path = os.path.join(cache, hashlib.sha256(url.encode()).hexdigest())
    if not os.path.exists(path):
        urllib.request.urlretrieve(url, path + ".tmp")
        os.rename(path + ".tmp", path)
    return path


def extra_source_url(opam, name):
    m = re.search(rf'(?ms)^extra-source "{re.escape(name)}" \{{\s*src:\s*"([^"]+)"', opam)
    return m.group(1)


def normalise_hunk_headers(patch):
    patch = re.sub(r"(?m)^index [0-9a-f]+\.\.[0-9a-f]+.*\n", "", patch)
    patch = re.sub(r"(?m)^@@ -(\d+) ", r"@@ -\1,1 ", patch)
    return re.sub(r"(?m)^(@@ -\d+,\d+) \+(\d+) ", r"\1 +\2,1 ", patch)


def autogen(wt):
    env = dict(os.environ, PATH=os.path.dirname(AUTOCONF_271) + ":" + os.environ["PATH"])
    r = subprocess.run(["sh", "tools/autogen", AUTOCONF_271], cwd=wt, env=env,
                       capture_output=True)
    if r.returncode != 0:
        sys.exit(f"autogen failed in {wt}:\n{r.stderr.decode()}")
    run("rm", "-rf", os.path.join(wt, "autom4te.cache"), os.path.join(wt, "configure~"))


def add_bootstrap(o, version):
    """The dra27 boot compiler is a development build: once configure marks
    the build as a release, re-bootstrap so the bytecode tools name the
    release's runtime."""
    if '"bootstrap"]' in o or '"coreboot"]' in o:
        return o
    o, n = re.subn(r'(?m)^(\s*)(\[make "-j%\{jobs\}%"\]\n)',
                   lambda m: f'{m.group(1)}[make "-j%{{jobs}}%" "core"]\n'
                             f'{m.group(1)}[make "-j%{{jobs}}%" "bootstrap"]\n'
                             + m.group(1) + m.group(2), o, count=1)
    if n != 1:
        sys.exit(f"{version}: could not find make in build")
    return o


def convert(ocaml, cache, pkg):
    opam_path = os.path.join(pkg, "opam")
    opam = open(opam_path).read()
    version = re.search(r"\.(\d+\.\d+\.\d+)\+dune$", pkg.rstrip("/")).group(1)
    tip = re.search(r"dra27/ocaml/([0-9a-f]{40})/boot/ocamlc", opam).group(1)
    patches = re.findall(r'"([^"]+)"',
                         re.search(r"(?m)^patches: \[([^\]]*)\]", opam).group(1))
    # Rebuild the forward tree in a worktree of the release tag.
    wt = os.path.join(cache, "work", f"bw-{version}")
    if os.path.exists(wt):
        run("git", "-C", ocaml, "worktree", "remove", "--force", wt)
    run("git", "-C", ocaml, "worktree", "add", "--detach", wt, version)
    major_minor = tuple(map(int, version.split(".")[:2]))
    regen = (os.environ.get("REGEN_RUNTIME_ID") == "1"
             and (5, 0) <= major_minor <= (5, 3))
    if regen:
        # Prove the toolchain first: autogen must reproduce the release's
        # own configure byte for byte.
        autogen(wt)
        if run("git", "status", "--porcelain", cwd=wt).strip():
            sys.exit(f"{version}: autogen does not reproduce the release configure")
    for p in patches:
        local = os.path.join(pkg, "files", p)
        src = local if os.path.exists(local) else fetch(extra_source_url(opam, p), cache)
        run("patch", "-p1", "-s", "--no-backup-if-mismatch", "-i", src, cwd=wt)
    if regen:
        autogen(wt)
    run("git", "add", "-A", "-f", cwd=wt)
    exclude = EXCLUDE + (["runtime/.depend"] if version in REGEN_RUNTIME_DEPEND else [])
    pathspec = ["."] + [f":!{e}" for e in exclude]
    patch = run("git", "diff", "--cached", "--text", "-U1", tip, "--", *pathspec,
                cwd=wt).decode()
    run("git", "-C", ocaml, "worktree", "remove", "--force", wt)
    patch = normalise_hunk_headers(patch)
    # Check it against the real archive.
    url = f"https://github.com/dra27/ocaml/archive/{tip}.tar.gz"
    tarball = fetch(url, cache)
    sha = hashlib.sha256(open(tarball, "rb").read()).hexdigest()
    chk = os.path.join(cache, "work", f"bwchk-{version}")
    run("rm", "-rf", chk)
    os.makedirs(chk)
    run("tar", "xzf", tarball, "-C", chk, "--strip-components=1")
    run("patch", "-p1", "-s", "--dry-run", cwd=chk, input=patch.encode())
    run("rm", "-rf", chk)
    # Rewrite the package.
    for f in os.listdir(os.path.join(pkg, "files")):
        os.remove(os.path.join(pkg, "files", f))
    open(os.path.join(pkg, "files", "relocatable.patch"), "w").write(patch)
    o = re.sub(r'(?ms)^url \{.*?^\}\n',
               f'url {{\n  src: "{url}"\n  checksum: "sha256={sha}"\n}}\n', opam)
    o = re.sub(r'(?m)^patches: \[[^\]]*\]', 'patches: ["relocatable.patch"]', o)
    for name in patches + ["boot/ocamlc", "boot/ocamllex"]:
        if name != "relocatable.patch":
            o = re.sub(rf'(?ms)^extra-source "{re.escape(name)}" \{{.*?^\}}\n', "", o)
    o = re.sub(
        r'(?ms)^description: """.*?"""',
        f'description: """\nOCaml {version} with the Relocatable OCaml patches by David '
        f'Allsopp\n(https://github.com/dra27/relocatable). The source is '
        f'dra27/ocaml at\n{tip},\nwhich carries the series and its bootstrapped '
        f'boot compiler;\nfiles/relocatable.patch turns it into the {version} '
        f'release."""', o, count=1)
    if regen:
        o = add_bootstrap(o, version)
    if version in REGEN_RUNTIME_DEPEND and '"depend"]' not in o:
        # Before the first make of the build.
        o, n = re.subn(r'(?m)^(\s*)(\[make "-j%\{jobs\}%")',
                       lambda m: f'{m.group(1)}[make "-C" "runtime" "depend"]\n'
                                 + m.group(1) + m.group(2), o, count=1)
        if n != 1:
            sys.exit(f"{version}: could not find make in build")
    if "raw.githubusercontent.com/dra27" in o or "alt-signal-stack" in o:
        sys.exit(f"{pkg}: leftover extra-source")
    open(opam_path, "w").write(o)
    print(f"{version}: tip {tip[:10]} patch {len(patch)} bytes")


if __name__ == "__main__":
    ocaml, cache, *pkgs = sys.argv[1:]
    for p in pkgs:
        convert(ocaml, cache, p)
