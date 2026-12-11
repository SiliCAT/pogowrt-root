#!/usr/bin/env python3
"""Only generate disposable fault-injection derivative of frozen F03a."""
import hashlib
from pathlib import Path
import sys
p=Path(sys.argv[1])
raw=p.read_bytes()
header=b"blob "+str(len(raw)).encode()+b"\0"
if hashlib.sha1(header+raw).hexdigest()!="946ba7750209119b01cc90e8b3c6a82c72531a66":
    raise SystemExit("F03a frozen source mismatch")
s=raw.decode()
def replace(old,new):
    global s
    if s.count(old)!=1:
        raise SystemExit("anchor mismatch: "+old)
    s=s.replace(old,new,1)
replace('struct movement {char src[128],dst[256];};',
'''static char scenario[16];
static void read_case(void){
    FILE *f=fopen("/.exitrd/exitrd/support/scenario","r");
    need(f!=NULL,"scenario");
    need(fgets(scenario,sizeof(scenario),f)!=NULL,"scenario read");
    fclose(f);scenario[strcspn(scenario,"\\n")]=0;
    printf("EXITRD_F03B_CASE=%s\\n",scenario);
}
struct movement {char src[128],dst[256];};''')
replace('    if(op("MS_MOVE",src,mount(src,dst,NULL,MS_MOVE,NULL)))return -1;',
'''    if(!strcmp(scenario,"B02")&&!strcmp(src,"/rom")){
        puts("EXITRD_F03B_INJECT missing move target");
        return op("MS_MOVE_INJECT",src,mount(src,"/.exitrd/exitrd/nonexistent-parent/rom",NULL,MS_MOVE,NULL));
    }
    if(op("MS_MOVE",src,mount(src,dst,NULL,MS_MOVE,NULL)))return -1;''')
replace('    puts("EXITRD_LOCK_ACQUIRED");',
'''    puts("EXITRD_LOCK_ACQUIRED");
    read_case();
    if(!strcmp(scenario,"B04")){
        int rc=run_script("/.exitrd/exitrd/support/exit-transaction","reboot");
        printf("EXITRD_F03B_DUPLICATE_RC=%d\\n",rc);
    }''')
replace('    release_layout();',
'''    if(!strcmp(scenario,"B03")){
        puts("EXITRD_F03B_INJECT missing remount target");
        remount_ro("/exitrd/nonexistent-mount","overlay");
    }
    release_layout();''')
Path(sys.argv[2]).write_text(s)
