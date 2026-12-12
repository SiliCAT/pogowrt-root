#!/usr/bin/env python3
"""Render isolated W02 candidate from copied canonical source; do not modify repository inputs."""
from pathlib import Path
import shutil
import sys

src = Path(sys.argv[1])
here = Path(__file__).resolve().parent
shutil.copyfile(here / "exit-action.h", src / "exit-action.h")

def replace(path, old, new):
    p = src / path
    s = p.read_text()
    if s.count(old) != 1:
        raise RuntimeError(f"{path}: exact source anchor mismatch: {old}")
    p.write_text(s.replace(old, new))

replace("request.c", "#include <dirent.h>", '#include <dirent.h>\n#include "exit-action.h"')
replace("request.c", 'if(argc!=2||strcmp(argv[1],"reboot")){',
        'if(!parse_exit_action(argc,argv)){')
replace("request.c", "usage: exitrd reboot (", "usage: exitrd {reboot|halt|poweroff} (")
replace("request.c", 'char *const args[]={"exit-transaction","reboot",NULL};',
        'char *const args[]={"exit-transaction",argv[1],NULL};')
replace("transaction.c", '#include "transaction-common.h"',
        '#include "transaction-common.h"\n#include "exit-action.h"')
replace("transaction.c", "static int controlled(void){", "static int controlled(const struct exit_action *action){")
replace("transaction.c", '    puts("EXITRD_LOCK_ACQUIRED");',
        '    puts("EXITRD_LOCK_ACQUIRED");\n    printf("EXITRD_ACTION=%s signal=%d\\n",action->name,action->signo);')
replace("transaction.c", "Original procd owns reboot.", "Original procd owns the final action.")
replace("transaction.c", '    if(op("native-reboot-signal","1",kill(1,SIGTERM)))return 1;',
        '    if(op(action->marker,"1",kill(1,action->signo)))return 1;')
replace("transaction.c", '    if(argc==2&&!strcmp(argv[1],"reboot"))return controlled();',
        '    const struct exit_action *action=parse_exit_action(argc,argv);\n    if(action)return controlled(action);')
replace("build-layout.sh", "Administrator request /.exitrd/exitrd/support/exitrd reboot is a handoff,",
        "Administrator request /.exitrd/exitrd/support/exitrd {reboot|halt|poweroff} is a handoff,")
