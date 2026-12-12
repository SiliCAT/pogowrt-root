/* F06.02 physical lab only: explicit opt-in plus exact board identity.
 * This is an accidental-use guard, not a security boundary against root. */
#ifndef EXITRD_PHYSICAL_GUARD_H
#define EXITRD_PHYSICAL_GUARD_H
#include <stdio.h>
#include <string.h>
#include <unistd.h>
static int physical_tokens(char *cmd) {
    unsigned count=0;
    char *save=NULL;
    for(char *p=strtok_r(cmd," \t\r\n",&save);p;p=strtok_r(NULL," \t\r\n",&save)){
        if(!strncmp(p,"pogowrt.exitrd=",15)){
            if(strcmp(p,"pogowrt.exitrd=physical-lab")||++count!=1)return 0;
        }else if(!strcmp(p,"pogowrt.exitrd"))return 0;
    }
    return count==1;
}
static int physical_board(const char *data,size_t n){
    size_t pos=0;int match=0;
    while(pos<n){
        const char *end=memchr(data+pos,0,n-pos);
        if(!end)return 0;
        if(!strcmp(data+pos,"cloudengines,pogoplugv4"))match=1;
        pos=(size_t)(end-data)+1;
    }
    return match;
}
#ifndef EXITRD_GUARD_FIXTURE
static int physical_eligible(void){
    if(getuid()!=0||geteuid()!=0)return 0;
    char cmd[4096],dt[4096];
    FILE *f=fopen("/proc/cmdline","r");
    if(!f)return 0;
    size_t n=fread(cmd,1,sizeof(cmd)-1,f);
    int ok=!ferror(f)&&feof(f)&&n>0;
    fclose(f);
    if(!ok||memchr(cmd,0,n))return 0;
    cmd[n]=0;
    if(!physical_tokens(cmd))return 0;
    f=fopen("/sys/firmware/devicetree/base/compatible","rb");
    if(!f)return 0;
    n=fread(dt,1,sizeof(dt),f);
    ok=!ferror(f)&&feof(f)&&n>0;
    fclose(f);
    return ok&&physical_board(dt,n);
}
#endif
#endif
