# resolve-prims-bytelink.py WT : port the series' prims.c, bytelink.ml and
# man/Makefile changes onto 4.14.0/4.14.1, which predate f7e273063 (strict
# primitive prototypes + guarded_primitives) and #11590 (quoted man dir).
import re, sys, os
os.chdir(sys.argv[1])

def blocks(s):
    return list(re.finditer(r"(?ms)^<<<<<<< ours\n(.*?)^=======\n(.*?)^>>>>>>> theirs\n", s))

# runtime/Makefile: keep the release's prims.c recipe, add the series' lines.
p = "runtime/Makefile"; s = open(p).read()
b = blocks(s); assert len(b) == 2, p
ours1 = b[0].group(1)
ours1 = ours1.replace("""	 echo '#include "caml/prims.h"'; \\\n""",
                      """	 echo '#include "caml/prims.h"'; \\\n	 echo '#include "build_config.h"'; \\\n""")
ours2 = b[1].group(1)
assert ours2.endswith("	 echo '  0 };') > prims.c\n")
ours2 = ours2[:-len("	 echo '  0 };') > prims.c\n")] + """	 echo '  0 };'; \\
	 echo; \\
	 echo 'enum caml_byte_program_mode {STANDARD, APPENDED, EMBEDDED};'; \\
   echo 'enum caml_byte_program_mode caml_byte_program_mode = STANDARD;'; \\
	 echo "const $(CHAR_OS) *caml_runtime_standard_library_default = \\
OCAML_STDLIB_DIR;") > prims.c
"""
s = s[:b[0].start()] + ours1 + s[b[0].end():b[1].start()] + ours2 + s[b[1].end():]
open(p, "w").write(s)

# man/Makefile: the series replaces both release lines.
p = "man/Makefile"; s = open(p).read()
b = blocks(s); assert len(b) == 1, p
s = s[:b[0].start()] + b[0].group(2) + s[b[0].end():]
open(p, "w").write(s)

# bytecomp/bytelink.ml: no guarded_primitives in the release; add only the
# series' EMBEDDED declaration, and emit the APPENDED primitive file header
# with output_string.
p = "bytecomp/bytelink.ml"; s = open(p).read()
b = blocks(s); assert len(b) == 2, p
assert b[0].group(1) == ""
ours = b[1].group(1)
old = """\\n#include <caml/misc.h>\\n";
       output_string outchan "static int caml_code[] = {\\n";
"""
assert ours.endswith(old), ours
ours = ours[:-len(old)] + """\\n#include <caml/misc.h>\\
\\n\\
\\nconst enum caml_byte_program_mode caml_byte_program_mode = EMBEDDED;\\n";
       output_string outchan "static int caml_code[] = {\\n";
"""
s = s[:b[0].start()] + s[b[0].end():b[1].start()] + ours + s[b[1].end():]
old = """         output_without_guarded_primitives poc
           "\\n#include <caml/mlvalues.h>";"""
assert s.count(old) == 1
s = s.replace(old, """         output_string poc "\\n#include <caml/mlvalues.h>";""")
assert "guarded_primitives" not in s
open(p, "w").write(s)
