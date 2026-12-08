# resolve-ranlib.py WT : 4.14.0 predates #11184 (stop calling ranlib on
# installed libraries). Take the series' INSTALL_ITEMS install rules and keep
# the release's post-install ranlib calls for physical installs.
import re, sys, os
os.chdir(sys.argv[1])
RL = 'ifeq "$(INSTALL_MODE)" "install"\n'

def blocks(s):
    return list(re.finditer(r"(?ms)^<<<<<<< ours\n(.*?)^=======\n(.*?)^>>>>>>> theirs\n", s))

def take_theirs(p, extras):
    """extras[i] is appended to the theirs side of conflict block i (None:
    nothing)."""
    s = open(p).read()
    b = blocks(s); assert len(b) == len(extras), (p, len(b))
    out, last = [], 0
    for m, extra in zip(b, extras):
        out += [s[last:m.start()], m.group(2), extra or ""]
        last = m.end()
    out.append(s[last:])
    s = "".join(out)
    assert "<<<<<<<" not in s
    open(p, "w").write(s)

def insert_after(p, anchor, text):
    s = open(p).read()
    assert s.count(anchor) == 1, (p, anchor)
    open(p, "w").write(s.replace(anchor, anchor + text))

def ranlib(cmd):
    return RL + "\t" + cmd + "\nendif\n"

# otherlibs/Makefile.otherlibs.common
p = "otherlibs/Makefile.otherlibs.common"
take_theirs(p, [None, None])
insert_after(p, "\t$(call INSTALL_ITEMS, $(STUBSLIB), lib)\n",
             ranlib('cd "$(INSTALL_LIBDIR)"; $(RANLIB) lib$(CLIBNAME).$(A)'))
insert_after(p, "\t   $(CAMLOBJS_NAT) $(LIBNAME).cmxa $(LIBNAME).$(A), lib)\n",
             ranlib('cd "$(INSTALL_LIBDIR)"; $(RANLIB) $(LIBNAME).a'))

# otherlibs/dynlink/Makefile
p = "otherlibs/dynlink/Makefile"
take_theirs(p, [None])
insert_after(p, "\t$(call INSTALL_ITEMS, $(NATOBJS) dynlink.cmxa dynlink.$(A), lib)\n",
             ranlib('cd "$(INSTALL_LIBDIR)" && $(RANLIB) dynlink.$(A)'))

# otherlibs/systhreads/Makefile
p = "otherlibs/systhreads/Makefile"
take_theirs(p, [None, None])
insert_after(p, "\t$(call INSTALL_ITEMS, libthreads.$(A), lib)\n",
             ranlib('cd "$(INSTALL_LIBDIR)"; $(RANLIB) libthreads.$(A)'))
insert_after(p, "\t$(call INSTALL_ITEMS, $(THREADS_NCOBJS) threads.cmxa threads.$(A), \\\n\t  lib, $(LIBNAME))\n",
             ranlib('cd "$(INSTALL_LIBDIR)"; $(RANLIB) libthreadsnat.$(A)\n\t'
                    'cd "$(INSTALL_LIBDIR)/$(LIBNAME)" && $(RANLIB) threads.$(A)'))

# stdlib/Makefile
p = "stdlib/Makefile"
take_theirs(p, [None])
insert_after(p, "\t$(call INSTALL_ITEMS, stdlib.cmxa stdlib.$(A) std_exit.$(O) *.cmx, lib)\n",
             ranlib('cd "$(INSTALL_LIBDIR)"; $(RANLIB) stdlib.$(A)'))

# Makefile (merged cleanly, but INSTALL_COMPLIBDIR no longer exists)
p = "Makefile"; s = open(p).read()
old = """	cd "$(INSTALL_COMPLIBDIR)" && \\
	   $(RANLIB) ocamlcommon.$(A) ocamlbytecomp.$(A) ocamloptcomp.$(A)
"""
assert s.count(old) == 1
s = s.replace(old, RL + """	cd "$(INSTALL_LIBDIR)/$(INSTALL_LIBDIR_COMPILERLIBS)" && \\
	   $(RANLIB) ocamlcommon.$(A) ocamlbytecomp.$(A) ocamloptcomp.$(A)
endif
""")
open(p, "w").write(s)
