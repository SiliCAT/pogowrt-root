/* F04 candidate. Included after controller's phase/pivoted and diagnostic helpers.
 * No shell execution, storage mutation, signal, mount, or reboot command.
 * Local serial is trusted administration, not an authentication boundary. */
#include <poll.h>
static void maintenance_status(void){
    printf("EXITRD_MAINT_STATUS phase=%s pivoted=%d owner=%ld native_request=not_sent\n",phase,pivoted,(long)getpid());
    identify("/exitrd/transaction.lock");
    dump("/exitrd/transaction.lock/phase");
    dump("/exitrd/transaction.lock/failure");
    dump("/exitrd/storage.state");
}
static void maintenance_loops(void){
    for(int i=0;i<2;i++){
        char p[128];
        snprintf(p,sizeof(p),"/sys/class/block/loop%d/dev",i);dump(p);
        snprintf(p,sizeof(p),"/sys/class/block/loop%d/ro",i);dump(p);
        snprintf(p,sizeof(p),"/sys/class/block/loop%d/loop/backing_file",i);dump(p);
        snprintf(p,sizeof(p),"/sys/class/block/loop%d/loop/offset",i);dump(p);
        snprintf(p,sizeof(p),"/sys/class/block/loop%d/loop/sizelimit",i);dump(p);
    }
}
static void maintenance_query(const char *s){
    if(!strcmp(s,"help"))puts("help status mounts loops processes pid1 memory");
    else if(!strcmp(s,"status"))maintenance_status();
    else if(!strcmp(s,"mounts")){dump("/proc/self/mountinfo");dump("/proc/1/mountinfo");}
    else if(!strcmp(s,"loops"))maintenance_loops();
    else if(!strcmp(s,"processes"))tasks(0,0);
    else if(!strcmp(s,"pid1")){
        const char *paths[]={"/proc/1/root","/proc/1/cwd","/proc/1/exe"};
        for(size_t i=0;i<3;i++){show(paths[i]);identify(paths[i]);}
        dump("/proc/1/status");dump("/proc/1/maps");all_fds("/proc/1");
    }else if(!strcmp(s,"memory"))dump("/proc/meminfo");
    else {puts("EXITRD_MAINT_UNKNOWN_COMMAND");return;}
    printf("EXITRD_MAINT_QUERY_END %s\n",s);
}
static void maintenance_console(int chroot_rc){
    int fd=-1;
    if(!chroot_rc){
        fd=open("/dev/console",O_RDONLY|O_NOCTTY|O_NONBLOCK|O_CLOEXEC);
        if(fd<0)printf("EXITRD_MAINT_CONSOLE_UNAVAILABLE errno=%d\n",errno);
        else if(!isatty(fd)){puts("EXITRD_MAINT_CONSOLE_NOT_TTY");close(fd);fd=-1;}
    }
    if(fd>=0){puts("EXITRD_MAINT_READY");puts("EXITRD_MAINT_PROMPT");}
    char line[64];size_t len=0;int invalid=0;
    double next=now();unsigned n=0;
    for(;;){
        double t=now();
        if(t>=next){printf("EXITRD_MAINTENANCE_ALIVE n=%u t=%.3f pid=%ld\n",n++,t,(long)getpid());next=t+5;}
        if(fd<0){sleep(1);continue;}
        struct pollfd p={.fd=fd,.events=POLLIN};
        int rc=poll(&p,1,500);
        if(rc<0&&errno==EINTR)continue;
        if(rc<0){printf("EXITRD_MAINT_POLL_ERROR errno=%d\n",errno);close(fd);fd=-1;continue;}
        if(!rc)continue;
        if(p.revents&POLLIN){
            unsigned char buf[128];ssize_t k=read(fd,buf,sizeof(buf));
            if(k<0&&(errno==EINTR||errno==EAGAIN))continue;
            if(k<=0){printf("EXITRD_MAINT_INPUT_END rc=%zd errno=%d\n",k,k<0?errno:0);close(fd);fd=-1;continue;}
            for(ssize_t i=0;i<k;i++){
                unsigned char c=buf[i];
                if(c=='\n'||c=='\r'){
                    if(invalid)puts("EXITRD_MAINT_INVALID_INPUT");
                    else if(len){line[len]=0;maintenance_query(line);}
                    len=0;invalid=0;puts("EXITRD_MAINT_PROMPT");
                }else if(c>=32&&c<=126&&len<sizeof(line)-1)line[len++]=(char)c;
                else invalid=1;
            }
        }else if(p.revents&(POLLERR|POLLHUP|POLLNVAL)){
            printf("EXITRD_MAINT_CONSOLE_EVENT=%d\n",p.revents);close(fd);fd=-1;
        }
    }
}
