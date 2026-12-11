#!/usr/bin/env python3
"""Freeze F03 inputs; generate F04 candidate + optional test-only injections."""
import hashlib
from pathlib import Path
import sys

layout,out,case=Path(sys.argv[1]),Path(sys.argv[2]),sys.argv[3]
def frozen(name,sha):
    b=(layout/name).read_bytes()
    if hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()!=sha:
        raise SystemExit("frozen input drift: "+name)
    return b.decode()
def replace(s,old,new):
    if s.count(old)!=1:
        raise SystemExit("anchor mismatch: "+old)
    return s.replace(old,new,1)
s=frozen("exit-transaction.c","946ba7750209119b01cc90e8b3c6a82c72531a66")
h=frozen("exit-common.h","3a037de4488f7946c3a1232387621ce03da20f1d")
h=replace(h,"static void fail(const char *s) {","static void record_failure(const char *,int);\nstatic void fail(const char *s) {")
h=replace(h,"    int e=errno;\n    fprintf(stderr,","    int e=errno;\n    record_failure(s,e);\n    fprintf(stderr,")
s=replace(s,'#include "exit-common.h"','#include "exit-common-f04.h"')
s=replace(s,'    printf("EXITRD_EXIT_BLOCKED reason=%s\\n",reason);','    record_failure(reason,-1);\n    printf("EXITRD_EXIT_BLOCKED reason=%s\\n",reason);')
s=replace(s,'static int pivoted,complete;', '''static int pivoted,complete,owned_lock;
static char failure_reason[256]="unrecorded";
static int failure_errno=-1;
static void record_failure(const char *s,int e){
    snprintf(failure_reason,sizeof(failure_reason),"%s",s);
    failure_errno=e;
}''')
s=replace(s,'    puts("EXITRD_LOCK_ACQUIRED");','    owned_lock=1;\n    puts("EXITRD_LOCK_ACQUIRED");')
s=replace(s,'static void maintenance(void){','#include "maintenance.h"\nstatic void maintenance(void){')
s=replace(s,'''    for(unsigned n=0;;n++){
        printf("EXITRD_MAINTENANCE_ALIVE n=%u t=%.3f pid=%ld\\n",n,now(),(long)getpid());
        sleep(5);
    }''','''    if(!rc&&owned_lock){
        FILE *f=fopen("/exitrd/transaction.lock/failure","w");
        if(f){
            int wr=fprintf(f,"reason=%s\\nerrno=%d\\npivoted=%d\\nowner=%ld\\n",failure_reason,failure_errno,pivoted,(long)getpid());
            int cl=fclose(f);
            printf("EXITRD_MAINT_RECORD write_rc=%d close_rc=%d\\n",wr,cl);
        }else printf("EXITRD_MAINT_RECORD_UNAVAILABLE errno=%d\\n",errno);
    }
    maintenance_console(rc);''')
# M00 normal candidate; fault injection only in independent lab variants.
if case=="M01":
    s=replace(s,'    if(op("MS_MOVE",src,mount(src,dst,NULL,MS_MOVE,NULL)))return -1;',
    '''    if(!strcmp(src,"/rom")){
        puts("EXITRD_F04_INJECT_PRE_PIVOT");
        return op("MS_MOVE_INJECT",src,mount(src,"/.exitrd/exitrd/nonexistent-parent/rom",NULL,MS_MOVE,NULL));
    }
    if(op("MS_MOVE",src,mount(src,dst,NULL,MS_MOVE,NULL)))return -1;''')
elif case=="M02":
    s=replace(s,'    release_layout();','    puts("EXITRD_F04_INJECT_POST_PIVOT");\n    remount_ro("/exitrd/nonexistent-mount","overlay");\n    release_layout();')
elif case!="M00":
    raise SystemExit("unsupported case")
(out/"exit-common-f04.h").write_text(h)
(out/"exit-transaction.generated.c").write_text(s)
