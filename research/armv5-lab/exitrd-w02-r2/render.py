#!/usr/bin/env python3
"""Apply W02.06 only to a temporary copy already rendered by W02 round 1."""
from pathlib import Path
import sys
src=Path(sys.argv[1])
here=Path(__file__).resolve().parent
def replace(path,old,new):
    p=src/path
    s=p.read_text()
    if s.count(old)!=1:
        raise RuntimeError(f"{path}: anchor mismatch: {old}")
    p.write_text(s.replace(old,new))

replace("stage2-layout.sh",
    '# Use the existing native file as the mount target; no upper copy.',
    (here/"entry-stage2.inc").read_text().rstrip()+"\n# Use the existing native file as the mount target; no upper copy.")
replace("stage2-layout.sh", 'echo "EXITRD_RESIDENCY_COUNT=$count"',
    '''echo "EXITRD_RESIDENCY_COUNT=$count"
echo W02_R2_ENTRY_TREE_AFTER_BINDS
entry_inventory /sysroot/sbin
for name in procd init; do
    [ "$("$bb" stat -L -c '%d:%i' "/sysroot/sbin/$name")" = "$("$bb" stat -L -c '%d:%i' "/sbin/$name")" ] || exit 1
done
[ "$("$bb" stat -L -c '%d:%i' /sysroot/sbin/mount_root)" = "$("$bb" stat -L -c '%d:%i' "$support/mount_root")" ] || exit 1
echo W02_R2_ENTRY_READY''')
replace("transaction.c", 'static int controlled(const struct exit_action *action){',
    '''static int entry_id;
static unsigned entry_ma,entry_mi;
static void load_entry(void) {
    FILE *f=fopen("/.exitrd/exitrd/entry.state","r");
    need(f!=NULL,"entry.state");
    int n=fscanf(f,"%d %u:%u",&entry_id,&entry_ma,&entry_mi);
    fclose(f);
    need(n==3&&entry_id>0,"entry.state format");
    require_mount("/sbin",entry_id,entry_ma,entry_mi,"overlay","ro");
}
static int controlled(const struct exit_action *action){''')
replace("transaction.c",'    load_layout();','    load_layout();load_entry();')
replace("transaction.c",'    puts("EXITRD_WRAPPER_MOVED");',
    '''    puts("EXITRD_WRAPPER_MOVED");
    if(move_one("/sbin","/.exitrd/kept-sbin",0)){free(before);return blocked("entry overlay move");}
    puts("W02_R2_ENTRY_MOVED");''')
replace("transaction.c",'    if(chdir("/.exitrd")||syscall(SYS_pivot_root,".","sysroot")){',
    '''    if(strstr(cmd," exitrd.w02.rollback=1")!=NULL){
        free(before);return blocked("W02 injected before reverse pivot");
    }
    if(chdir("/.exitrd")||syscall(SYS_pivot_root,".","sysroot")){''')
replace("transaction.c",'    snapshot("BLOCKED_BEFORE_PIVOT",0);',
    '''    puts("W02_R2_ROLLBACK_ENTRY_OBSERVATION");
    identify("/sbin/reboot");identify("/sbin/halt");identify("/sbin/poweroff");
    identify("/sbin/procd");identify("/sbin/init");identify("/sbin/mount_root");
    snapshot("BLOCKED_BEFORE_PIVOT",0);''')
replace("transaction.c",'    release_layout();',
    '''    require_mount("/kept-sbin",entry_id,entry_ma,entry_mi,"overlay","ro");
    un("/kept-sbin");mount_absent("/kept-sbin");
    puts("W02_R2_ENTRY_RELEASED");
    release_layout();''')
replace("transaction.c",'    if(op(action->marker,"1",kill(1,action->signo)))return 1;',
    '''    printf("W02_R2_FINAL_DISPATCH action=%s signal=%d\\n",action->name,action->signo);
    if(op(action->marker,"1",kill(1,action->signo)))return 1;''')
replace("build-layout.sh",
    'Native reboot bypass is not prevented. This is NOT a production shutdown replacement.',
    'W02.06 read-only /sbin view: experimental command routing only. Direct BusyBox/ubus/signals remain bypasses.\\nThis is NOT a production shutdown replacement.'.replace("\\n","\n"))
