"""One-off: turn the conflicted Makefile and tools/Makefile of the 4.09.0 merge
into the hand resolutions stored in resolutions/4.09.0. Kept to document how
each conflict block was resolved; gen.py only consumes the resolved files."""
import re, sys
wt, out = sys.argv[1:]

def blocks(text):
    return re.split(r"(?ms)^<<<<<<< ours\n(.*?)^=======\n(.*?)^>>>>>>> theirs\n",
                    text)

def resolve(path, picks):
    parts = blocks(open(f"{wt}/{path}").read())
    assert (len(parts) - 1) // 3 == len(picks), (path, len(parts))
    res = [parts[0]]
    for n, pick in enumerate(picks):
        ours, theirs, rest = parts[1 + 3 * n: 4 + 3 * n]
        res += [pick(ours, theirs), rest]
    open(f"{out}/{path}", "w").write("".join(res))

def sub(text, old, new):
    assert text.count(old) == 1, old
    return text.replace(old, new)

T = "\t"
# 1. 4.09.0 only has the reconfigure target on Unix (#8996 came later).
reconf = lambda o, t: sub(
    sub(t, "ADDITIONAL_CONFIGURE_ARGS ?=\n",
        'ADDITIONAL_CONFIGURE_ARGS ?=\nifeq "$(UNIX_OR_WIN32)" "unix"\n'),
    "$(ADDITIONAL_CONFIGURE_ARGS)\n", "$(ADDITIONAL_CONFIGURE_ARGS)\nendif\n")
# 2-4. 4.09.0 installs an explicit list of compilerlibs archives (#9076, which
# installs compilerlibs/*, came later), so keep the list.
cma = lambda o, t: sub(
    t, "$(call INSTALL_ITEMS, compilerlibs/*.cma, \\\n",
    "$(call INSTALL_ITEMS, \\\n"
    f"{T}    compilerlibs/ocamlcommon.cma compilerlibs/ocamlbytecomp.cma \\\n"
    f"{T}    compilerlibs/ocamltoplevel.cma, \\\n")
optcma = lambda o, t: (
    f"{T}$(call INSTALL_ITEMS, compilerlibs/ocamloptcomp.cma, \\\n"
    f"{T}  lib, $(INSTALL_LIBDIR_COMPILERLIBS))\n")
def cmxa(o, t):
    t = sub(t, "$(call INSTALL_ITEMS, compilerlibs/*.cmxa compilerlibs/*.$(A), \\\n",
            "$(call INSTALL_ITEMS, \\\n"
            f"{T}    compilerlibs/ocamlcommon.cmxa compilerlibs/ocamlcommon.$(A) \\\n"
            f"{T}    compilerlibs/ocamlbytecomp.cmxa compilerlibs/ocamlbytecomp.$(A) \\\n"
            f"{T}    compilerlibs/ocamloptcomp.cmxa compilerlibs/ocamloptcomp.$(A), \\\n")
    return sub(t, f"{T}     $(OPTTOPLEVELSTART:.cmo=.cmx) $(OPTTOPLEVELSTART:.cmo=.$(O)), \\\n",
               f"{T}     compilerlibs/ocamlopttoplevel.cmxa \\\n"
               f"{T}     compilerlibs/ocamlopttoplevel.$(A) \\\n"
               f"{T}     $(OPTTOPLEVELSTART:.cmo=.cmx) $(OPTTOPLEVELSTART:.cmo=.$(O)), \\\n")
resolve("Makefile", [reconf, cma, optcma, cmxa])

# tools/Makefile: without bytecode programs 4.09.0 installs tool.opt but no
# tool -> tool.opt link (fa36269c57 came later).
tool = lambda o, t: (
    t + f"{T}$(if $(wildcard $(1).opt), \\\n"
    f"{T}  $(call INSTALL_ITEM, $(1).opt, bin, , $(1).opt$(EXE), $(1)$(EXE)))\n"
    "else\n"
    f"{T}$(if $(wildcard $(1).opt), \\\n"
    f"{T}  $(call INSTALL_ITEM, $(1).opt, bin, , $(1).opt$(EXE)))\n")
parts_before = open(f"{wt}/tools/Makefile").read()
resolve("tools/Makefile", [tool])
r = open(f"{out}/tools/Makefile").read()
r = sub(r, "endif\n"
        f"{T}$(if $(wildcard $(1).opt), \\\n"
        f"{T}  $(call INSTALL_ITEM, $(1).opt, bin, , $(1).opt$(EXE), $(1)$(EXE)))\n"
        "endef\n", "endif\nendef\n")
open(f"{out}/tools/Makefile", "w").write(r)
