/* F05 canonical F03/F04 integration; retains disposable-lab guard. */
#include "transaction-common.h"
#include <ctype.h>
#include <glob.h>
#include "exit-release.h"
static double now(void) {
    struct timespec t;
    if(clock_gettime(CLOCK_MONOTONIC,&t))fail("clock");
    return t.tv_sec+t.tv_nsec/1e9;
}
static int op(const char *name,const char *path,int rc) {
    int e=rc<0?errno:0;
    printf("EXITRD_OP %s %s rc=%d errno=%d\n",name,path,rc,e);
    return rc;
}
static void identify(const char *p) {
    struct stat s;
    if(stat(p,&s)) { printf("EXITRD_STAT %s errno=%d\n",p,errno); return; }
    printf("EXITRD_STAT %s dev=%u:%u ino=%llu rdev=%u:%u\n",p,
        major(s.st_dev),minor(s.st_dev),(unsigned long long)s.st_ino,
        major(s.st_rdev),minor(s.st_rdev));
}
static void all_fds(const char *base) {
    char p[256],q[512];
    snprintf(p,sizeof(p),"%s/fd",base);
    DIR *d=opendir(p);
    if(!d){printf("EXITRD_FD_UNAVAILABLE %s errno=%d\n",base,errno);return;}
    struct dirent *e;
    while((e=readdir(d))) {
        if(e->d_name[0]=='.')continue;
        snprintf(q,sizeof(q),"%s/%.32s",p,e->d_name);
        show(q); identify(q);
        snprintf(q,sizeof(q),"%s/fdinfo/%.32s",base,e->d_name); dump(q);
    }
    closedir(d);
}
/* Returns 1 for live userspace, 0 for kernel/zombie, -1 for uncertain. */
static int task_kind(long pid,int *parent) {
    char p[128],line[4096],state; unsigned long flags;
    snprintf(p,sizeof(p),"/proc/%ld/stat",pid);
    FILE *f=fopen(p,"r");
    if(!f)return errno==ENOENT||errno==ESRCH?0:-1;
    int ok=fgets(line,sizeof(line),f)!=NULL;
    fclose(f);
    char *end=ok?strrchr(line,')'):NULL;
    if(!end||sscanf(end+1," %c %d %*d %*d %*d %*d %lu",&state,parent,&flags)!=3)return -1;
    return !(flags&0x00200000UL) && state!='Z' && state!='X';
}
static int tasks(int detailed,int stop_ask) {
    DIR *d=opendir("/proc");
    if(!d){printf("EXITRD_TASK_SCAN errno=%d\n",errno);return -1;}
    struct dirent *e; int count=0; struct stat ask;
    int have_ask=stat("/sbin/askfirst",&ask)==0;
    unsigned long long ns_seen[64]; size_t ns_count=0;
    while((e=readdir(d))) {
        char *end; long n=strtol(e->d_name,&end,10);
        if(*end||n<=0)continue;
        int parent=-1,kind=task_kind(n,&parent);
        if(kind==0)continue;
        if(n!=1&&n!=(long)getpid())count++;
        char p[128],base[64];
        snprintf(base,sizeof(base),"/proc/%ld",n);
        snprintf(p,sizeof(p),"%s/exe",base);
        printf("EXITRD_TASK pid=%ld ppid=%d kind=%d\n",n,parent,kind);
        show(p);
        if(stop_ask&&kind==1&&parent==1&&have_ask) {
            int fd=syscall(SYS_pidfd_open,(pid_t)n,0);
            if(fd>=0){
                struct stat s; int pp=-1;
                if(stat(p,&s)==0&&same(s,ask)&&task_kind(n,&pp)==1&&pp==1)
                    op("askfirst-TERM",p,syscall(SYS_pidfd_send_signal,fd,SIGTERM,NULL,0));
                close(fd);
            } else printf("EXITRD_PIDFD_UNAVAILABLE pid=%ld errno=%d\n",n,errno);
        }
        if(!detailed)continue;
        identify(p);
        const char *attrs[]={"root","cwd","ns/mnt","ns/pid","ns/net"};
        for(size_t i=0;i<sizeof(attrs)/sizeof(attrs[0]);i++){
            snprintf(p,sizeof(p),"%s/%s",base,attrs[i]);show(p);
        }
        snprintf(p,sizeof(p),"%s/ns/mnt",base);
        struct stat ns;
        if(stat(p,&ns)==0) {
            size_t i=0;while(i<ns_count&&ns_seen[i]!=(unsigned long long)ns.st_ino)i++;
            if(i==ns_count&&ns_count<64){
                ns_seen[ns_count++]=ns.st_ino;
                snprintf(p,sizeof(p),"%s/mountinfo",base);dump(p);
            }
        }
        all_fds(base);
    }
    closedir(d);
    printf("EXITRD_TASK_RESIDUAL=%d\n",count);return count;
}
static void snapshot(const char *label,int detailed) {
    double start=now();
    printf("===== EXITRD %s BEGIN monotonic=%.3f =====\n",label,start);
    dump("/proc/1/status");dump("/proc/1/maps");dump("/proc/1/mountinfo");
    dump("/proc/1/smaps_rollup");dump("/proc/meminfo");
    identify("/proc/1/exe");identify("/proc/1/root");identify("/proc/1/cwd");
    all_fds("/proc/1");
    if(detailed)tasks(1,0);
    printf("===== EXITRD %s END elapsed=%.3f =====\n",label,now()-start);
}
static int rpc(const char *method,const char *name) {
    char arg[128];snprintf(arg,sizeof(arg),"{\"name\":\"%s\"}",name);
    pid_t p=fork();if(p<0)return -1;
    if(p==0){execl("/bin/ubus","ubus","-t","1","call","service",method,arg,(char*)NULL);_exit(127);}
    int status;pid_t w;
    do{w=waitpid(p,&status,0);}while(w<0&&errno==EINTR);
    int rc=w==p&&WIFEXITED(status)?WEXITSTATUS(status):-1;
    printf("EXITRD_RPC %s %s rc=%d\n",method,name,rc);return rc;
}
#include "exit-services.h"
struct movement {char src[128],dst[256];};
static struct movement moved_mounts[20];static size_t moved_count;
static int move_one(const char *src,const char *dst,int file) {
    if(moved_count==20)return -1;
    if(file){
        int fd=open(dst,O_CREAT|O_WRONLY|O_CLOEXEC,0600);
        if(fd<0)return op("create-move-target",dst,-1);
        close(fd);
    }else if(mkdir(dst,0755)&&errno!=EEXIST)return op("mkdir",dst,-1);
    if(op("MS_MOVE",src,mount(src,dst,NULL,MS_MOVE,NULL)))return -1;
    snprintf(moved_mounts[moved_count].src,sizeof(moved_mounts[0].src),"%s",src);
    snprintf(moved_mounts[moved_count].dst,sizeof(moved_mounts[0].dst),"%s",dst);
    moved_count++;return 0;
}
static int blocked(const char *reason) {
    record_failure(reason,-1);
    printf("EXITRD_EXIT_BLOCKED reason=%s\n",reason);
    while(moved_count){
        struct movement *m=&moved_mounts[--moved_count];
        op("rollback-MS_MOVE",m->dst,mount(m->dst,m->src,NULL,MS_MOVE,NULL));
    }
    snapshot("BLOCKED_BEFORE_PIVOT",0);
    return 1;
}
static int ram_maps(dev_t ram,dev_t tmp) {
    FILE *f=fopen("/proc/1/maps","r");if(!f)return 0;
    char line[8192],path[4096];unsigned ma,mi;unsigned long long ino;int valid=1,count=0;
    while(fgets(line,sizeof(line),f)){
        path[0]=0;
        if(sscanf(line,"%*s %*s %*s %x:%x %llu %4095[^\n]",&ma,&mi,&ino,path)<3||!ino)continue;
        dev_t d=makedev(ma,mi);count++;
        if(d!=ram&&!(d==tmp&&strstr(path,"/tmp/shm/udebug."))){
            printf("EXITRD_NONRAM_MAP %s",line);valid=0;
        }
    }
    if(ferror(f))valid=0;
    fclose(f);printf("EXITRD_FILE_MAPS=%d admissible=%d\n",count,valid);return valid&&count;
}
static int pivoted,complete,owned_lock;
static char failure_reason[256]="unrecorded";
static int failure_errno=-1;
static void record_failure(const char *s,int e){
    snprintf(failure_reason,sizeof(failure_reason),"%s",s);
    failure_errno=e;
}
static const char *phase="LOCKED";
static void set_phase(const char *p){
    phase=p;
    printf("EXITRD_PHASE=%s\n",p);
    const char *path=pivoted?"/exitrd/transaction.lock/phase":"/.exitrd/exitrd/transaction.lock/phase";
    FILE *f=fopen(path,"w");
    if(!f)fail("record phase");
    int rc=fprintf(f,"%s\n",p);
    int close_rc=fclose(f);
    need(rc>=0&&close_rc==0,"record phase");
}
#include "maintenance.h"
static void maintenance(void){
    if(complete)return;
    printf("EXITRD_NO_NATIVE_REQUEST phase=%s pivoted=%d\n",phase,pivoted);
    const char *ram=pivoted?"/":"/.exitrd";
    int rc=chdir(ram);
    if(!rc)rc=chroot(".");
    if(!rc)rc=chdir("/");
    printf("EXITRD_MAINTENANCE chroot_rc=%d errno=%d\n",rc,rc?errno:0);
    identify("/");identify("/proc/self/exe");identify("/proc/self/root");identify("/proc/self/cwd");
    dump("/proc/self/mountinfo");
    if(!rc&&owned_lock){
        FILE *f=fopen("/exitrd/transaction.lock/failure","w");
        if(f){
            int wr=fprintf(f,"reason=%s\nerrno=%d\npivoted=%d\nowner=%ld\n",failure_reason,failure_errno,pivoted,(long)getpid());
            int cl=fclose(f);
            printf("EXITRD_MAINT_RECORD write_rc=%d close_rc=%d\n",wr,cl);
        }else printf("EXITRD_MAINT_RECORD_UNAVAILABLE errno=%d\n",errno);
    }
    maintenance_console(rc);
}
static int controlled(void){
    /* Explicit disposable-lab opt-in, not a deployable command. */
    FILE *f=fopen("/proc/cmdline","r");char cmd[2048];
    if(!f)return 2;
    int ok=fgets(cmd,sizeof(cmd),f)!=NULL;fclose(f);
    if(!ok||!strstr(cmd,"rdinit=/init")||!strstr(cmd,"console=ttyAMA0")||!strstr(cmd,"exitrd.lab=1"))return 2;
    if(mkdir("/.exitrd/exitrd/transaction.lock",0700)){
        printf("EXITRD_LOCK_REFUSED errno=%d\n",errno);return 1;
    }
    if(atexit(maintenance))return 1;
    owned_lock=1;
    puts("EXITRD_LOCK_ACQUIRED");
    set_phase("PREPARE");
    struct stat m=sid("/.exitrd"),old=sid("/"),tmp=sid("/tmp"),exe=sid("/proc/1/exe");
    if(m.st_dev==old.st_dev||!same(exe,sid("/.exitrd/sbin/procd"))||!ram_maps(m.st_dev,tmp.st_dev))return blocked("PID1 residency");
    if(!same(sid("/proc/1/root"),old)||!same(sid("/proc/1/cwd"),old))return blocked("PID1 root/cwd");
    load_layout();
    close_extra();snapshot("T07_CONTROLLED_ENTRY",1);
    stop_k();
    double start=now();
    const char *services[]={"network","sysntpd","packet_steering","dropbear","firewall","log","urngd","cron","gpio_switch","system","ubihealthd","urandom_seed"};
    if(enumerate_delete(services,sizeof(services)/sizeof(services[0]),start))return blocked("service enumeration or RPC budget");
    rpc("list","ubus");rpc("delete","ubus");
    if(now()-start>120.0)return blocked("ubus time budget");
    set_phase("CONVERGE");
    /* Moving /dev makes the old console path unavailable to the native
     * askfirst respawn check. Keep the actual console mount/FD intact. */
    if(move_one("/dev","/.exitrd/live-dev",0))return blocked("dev move");
    tasks(0,1);
    double quiet=0;
    while(now()-start<180.0){
        int count=tasks(0,0);double t=now();
        if(count==0){if(!quiet)quiet=t;if(t-quiet>=1.2)break;}else quiet=0;
        usleep(500000);
    }
    if(!quiet||now()-quiet<1.2)return blocked("remaining userspace");
    /* Record exact FD/map continuity before the remaining mount moves. */
    char *before=maps();
    struct stat console[3];int ids[3];char path[256];
    for(int i=0;i<3;i++){
        snprintf(path,sizeof(path),"/proc/1/fd/%d",i);console[i]=sid(path);
        snprintf(path,sizeof(path),"/proc/1/fdinfo/%d",i);ids[i]=mount_id(path);
    }
    set_phase("COMMIT_PRE_PIVOT");
    if(move_one("/tmp","/.exitrd/tmp",0)||move_one("/sys","/.exitrd/live-sys",0)||
       move_one("/boot","/.exitrd/storage/boot",0)||move_one("/rom","/.exitrd/storage/rom",0)||
       move_one("/overlay","/.exitrd/storage/upper",0)) {free(before);return blocked("mount move");}
    /* Keep live /proc until last; retained proc under management root stays accessible. */
    {
        md("/.exitrd/kept-elf");
        FILE *list=fopen("/.exitrd/exitrd/residency.list","r");
        if(!list){free(before);return blocked("object list");}
        char obj[128];int n=0,err=0;
        while(fgets(obj,sizeof(obj),list)){
            obj[strcspn(obj,"\n")]=0;
            char src[160],dst[160];snprintf(src,sizeof(src),"%s",obj);snprintf(dst,sizeof(dst),"/.exitrd/kept-elf/%02d",n++);
            if(move_one(src,dst,1)){err=1;break;}
        }
        fclose(list);
        if(err){free(before);return blocked("ELF mount move");}
    }
    /* Extra transient file bind, not an ELF residency role. Move through the
     * existing reversible mount transaction after service convergence. */
    if(!same(sid("/sbin/mount_root"),sid("/.exitrd/exitrd/support/mount_root")) ||
       move_one("/sbin/mount_root","/.exitrd/kept-elf/mount-root-wrapper",1)) {
        free(before);return blocked("wrapper mount move");
    }
    if(!same(sid("/.exitrd/kept-elf/mount-root-wrapper"),sid("/.exitrd/exitrd/support/mount_root"))) {
        free(before);return blocked("wrapper mount identity");
    }
    puts("EXITRD_WRAPPER_MOVED");
    if(tasks(0,0)!=0||now()-start>180.0){free(before);return blocked("late residual or budget");}
    if(move_one("/proc","/.exitrd/live-proc",0)){free(before);return blocked("proc move");}
    if(chdir("/.exitrd")||syscall(SYS_pivot_root,".","sysroot")){
        int e=errno;
        op("rollback-chdir","/",chdir("/"));
        printf("EXITRD_PIVOT errno=%d\n",e);
        free(before);
        return blocked("reverse pivot");
    }
    /* From this point no rollback or force fallback. Original procd owns reboot. */
    pivoted=1;
    need(chdir("/")==0,"post pivot cwd");
    set_phase("COMMIT_POST_PIVOT");
    puts("EXITRD_REVERSE_PIVOT");
    need(same(sid("/proc/1/root"),m)&&same(sid("/proc/1/cwd"),m),"PID1 root/cwd continuity");
    for(int i=0;i<3;i++){
        snprintf(path,sizeof(path),"/proc/1/fd/%d",i);need(same(sid(path),console[i]),"console inode");
        snprintf(path,sizeof(path),"/proc/1/fdinfo/%d",i);need(mount_id(path)==ids[i],"console mount ID");
    }
    char *after=maps();need(!strcmp(before,after)&&same(exe,sid("/proc/1/exe")),"PID1 file maps continuity");
    free(before);free(after);
    puts("EXITRD_MAPS_AND_CONSOLE_CONTINUOUS");
    snapshot("T08_REVERSE_PIVOT",0);
    set_phase("RELEASE");
    release_layout();
    snapshot("T09_STORAGE_RELEASED",0);
    set_phase("STORAGE_RELEASED");
    printf("EXITRD_TRANSACTION_CONVERGE_COMMIT_SECONDS=%.3f\n",now()-start);
    set_phase("NATIVE_REQUESTED");
    if(op("native-reboot-signal","1",kill(1,SIGTERM)))return 1;
    complete=1;
    return 0;
}
int main(int argc,char **argv){
    setvbuf(stdout,NULL,_IONBF,0);
    if(argc==2&&!strcmp(argv[1],"reboot"))return controlled();
    return 2;
}
