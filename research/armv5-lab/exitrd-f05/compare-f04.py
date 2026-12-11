#!/usr/bin/env python3
"""Observe canonical vs frozen F04 M00; differences are evidence, not gates."""
import difflib
import hashlib
from pathlib import Path
import subprocess
import sys

layout, derive, out = map(Path,sys.argv[1:])
reference=out/"reference-f04"
reference.mkdir()
rc=subprocess.run([sys.executable,str(derive),str(layout),str(reference),"M00"]).returncode
print("F05_REFERENCE_GENERATION_RC=%d"%rc)
if rc:
    # Reference generation is an execution operation; expose its actual failure.
    sys.exit(rc)
pairs=[
    ("transaction.c","exit-transaction.generated.c",
     '/* F05 canonical F03/F04 integration; retains disposable-lab guard. */',
     '/* F03a engineering candidate from frozen F07-B/E; lab-only guard. */'),
    ("transaction-common.h","exit-common-f04.h",
     '/* Private primitives adapted from frozen N08; used by transaction.c. */',
     '/* Private primitives adapted from frozen N08; used by exit-transaction.c. */')
]
for canonical,historical,new,old in pairs:
    actual=(layout/canonical).read_text()
    expected=(reference/historical).read_text()
    print("F05_SOURCE canonical=%s reference=%s"%(canonical,historical))
    print("F05_SOURCE_SHA256 canonical=%s reference=%s"%(hashlib.sha256(actual.encode()).hexdigest(),hashlib.sha256(expected.encode()).hexdigest()))
    normalized=actual.replace(new,old,1)
    if canonical=="transaction.c":
        normalized=normalized.replace('#include "transaction-common.h"','#include "exit-common-f04.h"',1)
    diff=list(difflib.unified_diff(expected.splitlines(keepends=True),normalized.splitlines(keepends=True),fromfile=historical,tofile=canonical))
    print("F05_SOURCE_NORMALIZED_EQUAL=%d diff_lines=%d"%(normalized==expected,len(diff)))
    print("".join(diff),end="")
