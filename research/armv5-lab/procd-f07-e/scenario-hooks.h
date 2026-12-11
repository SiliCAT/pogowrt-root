/* E controlled experiments only. Retained RAM directory lock and failure owner. */
#include <ctype.h>
static char scenario[32];
static int e_pivoted,e_complete;
static void read_scenario(void){
    FILE *f=fopen("/.f07/f07/scenario","r");
    need(f!=NULL,"scenario file");
    need(fgets(scenario,sizeof(scenario),f)!=NULL,"scenario read");
    fclose(f);scenario[strcspn(scenario,"\n")]=0;
    printf("F07_E_CASE=%s\n",scenario);
}
static int service_name(const char *s){
    size_t n=strlen(s);
    if(!n||n>=64)return 0;
    for(size_t i=0;i<n;i++){
        unsigned char c=(unsigned char)s[i];
        if(!isalnum(c)&&c!='-'&&c!='_'&&c!='.')return 0;
    }
    return 1;
}
static int e_run(const char *path,const char *arg){
    pid_t p=fork();
    if(p<0)return -1;
    if(!p){execl(path,path,arg,(char*)NULL);_exit(127);}
    int status;pid_t w;
    do{w=waitpid(p,&status,0);}while(w<0&&errno==EINTR);
    return w==p&&WIFEXITED(status)?WEXITSTATUS(status):-1;
}
static int enumerate_delete(const char **priority,size_t n,double start){
    for(int round=0;round<4;round++){
        char names[128][64],line[256];size_t count=0;int bad=0;
        FILE *f=popen("/bin/sh /.f07/f07/list-services","r");
        if(!f)return -1;
        while(fgets(line,sizeof(line),f)){
            if(!strchr(line,'\n')){bad=1;continue;}
            line[strcspn(line,"\n")]=0;
            if(!service_name(line)||count==128){bad=1;continue;}
            size_t i=0;while(i<count&&strcmp(names[i],line))i++;
            if(i==count){snprintf(names[count],sizeof(names[0]),"%.63s",line);count++;}
        }
        if(ferror(f))bad=1;
        int status=pclose(f);
        printf("F07_E_ENUM round=%d count=%zu status=%d unsupported=%d\n",round+1,count,status,bad);
        if(status||bad)return -1;
        size_t nonbus=0;
        for(size_t i=0;i<count;i++){printf("F07_E_ENUM_NAME=%s\n",names[i]);if(strcmp(names[i],"ubus"))nonbus++;}
        if(!round){
            int rc=e_run("/bin/sh","/.f07/f07/register-late");
            printf("F07_E_LATE_REGISTER_RC=%d\n",rc);
            if(rc)return -1;
        }else if(!nonbus)return 0;
        for(size_t k=0;k<n;k++)for(size_t i=0;i<count;i++){
            if(strcmp(names[i],priority[k]))continue;
            if(now()-start>120.0)return -1;
            rpc("delete",names[i]);names[i][0]=0;
        }
        for(size_t i=0;i<count;i++){
            if(!names[i][0]||!strcmp(names[i],"ubus"))continue;
            if(now()-start>120.0)return -1;
            rpc("delete",names[i]);
        }
        sleep(1);
    }
    /* Bounded rounds do not assert the service set is frozen. */
    puts("F07_E_ENUM_ROUND_LIMIT");
    return 0;
}
static void e_maintenance(void){
    if(e_complete)return;
    puts("F07_E_NO_NATIVE_REQUEST");
    const char *ram=e_pivoted?"/":"/.f07";
    int rc=chdir(ram);
    if(rc==0)rc=chroot(".");
    if(rc==0)rc=chdir("/");
    printf("F07_E_MAINTENANCE chroot_rc=%d errno=%d pivoted=%d\n",rc,rc?errno:0,e_pivoted);
    identify("/");identify("/proc/self/exe");identify("/proc/self/root");identify("/proc/self/cwd");
    show("/proc/1/root");show("/proc/self/root");
    dump("/proc/self/mountinfo");all_fds("/proc/self");
    for(unsigned i=0;;i++){
        printf("F07_E_MAINTENANCE_ALIVE n=%u t=%.3f pid=%ld\n",i,now(),(long)getpid());
        sleep(5);
    }
}
static int e_begin(void){
    /* Lock before any service shutdown; no stale lock reclamation. */
    FILE *f=fopen("/proc/cmdline","r");char cmd[2048];
    if(!f)return 1;
    int ok=fgets(cmd,sizeof(cmd),f)!=NULL;fclose(f);
    if(!ok||!strstr(cmd,"rdinit=/init")||!strstr(cmd,"console=ttyAMA0"))return 1;
    if(mkdir("/.f07/f07/transaction.lock",0700)){
        printf("F07_E_LOCK_REFUSED errno=%d\n",errno);return 1;
    }
    puts("F07_E_LOCK_ACQUIRED");
    if(atexit(e_maintenance)){puts("F07_E_MAINTENANCE_REGISTER_ERROR");return 1;}
    read_scenario();
    if(!strcmp(scenario,"E05")){
        pid_t p=fork();
        if(p<0)return 1;
        if(!p){execl("/.f07/bin/f07-exit-lab","f07-exit-lab","controlled","R02",(char*)NULL);_exit(127);}
        int st;pid_t w;do{w=waitpid(p,&st,0);}while(w<0&&errno==EINTR);
        printf("F07_E_DUPLICATE_RC=%d\n",w==p&&WIFEXITED(st)?WEXITSTATUS(st):-1);
    }
    /* Known frozen native K sequence, excluding storage hook; no implicit
       success claim for any nonzero script return. */
    const char *ks[]={"K10gpio_switch","K50dropbear","K89log","K90boot","K90network","K90sysfixtime"};
    for(size_t i=0;i<sizeof(ks)/sizeof(ks[0]);i++){
        char path[128];snprintf(path,sizeof(path),"/etc/rc.d/%s",ks[i]);
        int rc=e_run(path,"shutdown");
        printf("F07_E_MANUAL_K %s rc=%d\n",path,rc);
        if(rc)return 1;
    }
    return 0;
}
