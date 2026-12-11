#!/usr/bin/env python3
"""Generate only the experimental C derivative; reject source drift."""
import pathlib
import sys

src = pathlib.Path(sys.argv[1]).read_text()
def replace(old, new):
    global src
    if src.count(old) != 1:
        raise SystemExit("F07-C source anchor mismatch: " + old[:100])
    src = src.replace(old, new, 1)

replace('#include <sys/mman.h>', '#include <sys/mman.h>\n#include <ctype.h>')
replace('struct movement {char src[128],dst[256];};',
        '#include "scenario-hooks.h"\nstruct movement {char src[128],dst[256];};')
replace('    if(op("MS_MOVE",src,mount(src,dst,NULL,MS_MOVE,NULL)))return -1;',
'''    if(!strcmp(scenario,"E02a") && !strcmp(src,"/rom")){
        puts("F07_E_INJECT missing rom target");
        return op("MS_MOVE_INJECT",src,mount(src,"/.f07/f07/f07-missing-target",NULL,MS_MOVE,NULL));
    }
    if(!strcmp(scenario,"C06m") && !strcmp(src,"/rom")){
        puts("F07_C_INJECT missing move target");
        return op("MS_MOVE_INJECT",src,mount(src,"/.f07/f07/f07-missing-target",NULL,MS_MOVE,NULL));
    }
    if(op("MS_MOVE",src,mount(src,dst,NULL,MS_MOVE,NULL)))return -1;''')
replace('    close_extra();snapshot("T07_K90_ENTRY",1);',
'''    close_extra();snapshot("T07_K90_ENTRY",1);
    read_scenario();
    if(!strcmp(scenario,"C06t")){
        puts("F07_C_INJECT sleep 18 before service deletion");
        double t=now();
        unsigned left=18;
        while(left)left=sleep(left);
        printf("F07_C_TIMEOUT_SLEEP_RETURN elapsed=%.3f\\n",now()-t);
    }''')
replace('''    for(size_t i=0;i<sizeof(services)/sizeof(services[0]);i++){
        if(now()-start>6.0)return blocked("RPC time budget");
        rpc("delete",services[i]);
    }''',
'''    if(!strcmp(scenario,"E03")){
        if(enumerate_delete(services,sizeof(services)/sizeof(services[0]),start))
            return blocked("enumeration execution or RPC budget");
    }else{
        if(!strcmp(scenario,"E01a")||!strcmp(scenario,"E01b"))
            rpc("delete","f07-work");
        for(size_t i=0;i<sizeof(services)/sizeof(services[0]);i++){
            if(now()-start>6.0)return blocked("RPC time budget");
            rpc("delete",services[i]);
        }
    }''')
replace('    sync();remount_ro("/sysroot","overlay");remount_ro("/storage/upper","ext4");',
'''    if(!strcmp(scenario,"E02b")){
        puts("F07_E_INJECT missing remount target after pivot");
        remount_ro("/f07/never-mounted","overlay");
    }
    sync();remount_ro("/sysroot","overlay");remount_ro("/storage/upper","ext4");''')
replace('    if(argc==3&&!strcmp(argv[1],"exit"))return native_exit(argv[2]);',
'''    if(argc==3&&!strcmp(argv[1],"exit"))return native_exit(argv[2]);
    if(argc==3&&!strcmp(argv[1],"controlled")){
        puts("F07_D_CONTROLLED_BEGIN");
        int rc=native_exit(argv[2]);
        printf("F07_D_CONTROLLED_RETURN rc=%d\\n",rc);
        if(rc!=0){
            puts("F07_D_NO_NATIVE_REQUEST");
            for(int i=0;i<5;i++){sleep(2);printf("F07_D_REFUSAL_ALIVE n=%d\\n",i);}
            return rc;
        }
        puts("F07_D_STORAGE_RELEASED_REQUEST_PID1");
        return op("native-reboot-signal","1",kill(1,SIGTERM))?1:0;
    }''')
replace('    if(now()-start>8.0)return blocked("ubus time budget");',
        '    if(now()-start>120.0)return blocked("ubus time budget");')
replace('    while(now()-start<10.0){','    while(now()-start<180.0){')
replace('        usleep(200000);','        usleep(500000);')
replace('if(tasks(0,0)!=0||now()-start>11.0)','if(tasks(0,0)!=0||now()-start>180.0)')
replace('if(now()-start>6.0)return blocked("RPC time budget");',
        'if(now()-start>120.0)return blocked("RPC time budget");')
replace('    puts("F07_REVERSE_PIVOT");',
        '    e_pivoted=1;\n    puts("F07_REVERSE_PIVOT");')
replace('''    if(argc==3&&!strcmp(argv[1],"controlled")){
        puts("F07_D_CONTROLLED_BEGIN");
        int rc=native_exit(argv[2]);
        printf("F07_D_CONTROLLED_RETURN rc=%d\\n",rc);
        if(rc!=0){
            puts("F07_D_NO_NATIVE_REQUEST");
            for(int i=0;i<5;i++){sleep(2);printf("F07_D_REFUSAL_ALIVE n=%d\\n",i);}
            return rc;
        }
        puts("F07_D_STORAGE_RELEASED_REQUEST_PID1");
        return op("native-reboot-signal","1",kill(1,SIGTERM))?1:0;
    }''',
'''    if(argc==3&&!strcmp(argv[1],"controlled")){
        if(strcmp(argv[2],"R02"))return 2;
        if(e_begin())return 1;
        int rc=native_exit(argv[2]);
        printf("F07_E_CONTROLLED_RETURN rc=%d\\n",rc);
        if(rc!=0)return rc;
        puts("F07_E_STORAGE_RELEASED_REQUEST_PID1");
        if(op("native-reboot-signal","1",kill(1,SIGTERM)))return 1;
        e_complete=1;
        return 0;
    }''')
pathlib.Path(sys.argv[2]).write_text(src)
