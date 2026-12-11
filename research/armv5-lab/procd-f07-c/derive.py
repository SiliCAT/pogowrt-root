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
'''    if(!strcmp(scenario,"C06m") && !strcmp(src,"/rom")){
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
'''    if(!strcmp(scenario,"C07")){
        if(enumerate_delete(services,sizeof(services)/sizeof(services[0]),start))
            return blocked("enumeration execution or RPC budget");
    }else{
        if(!strcmp(scenario,"C03w")||!strcmp(scenario,"C03s")||!strcmp(scenario,"C04"))
            rpc("delete","f07-work");
        for(size_t i=0;i<sizeof(services)/sizeof(services[0]);i++){
            if(now()-start>6.0)return blocked("RPC time budget");
            rpc("delete",services[i]);
        }
    }''')
pathlib.Path(sys.argv[2]).write_text(src)
