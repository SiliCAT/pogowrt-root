/* F07-B disposable QEMU only. Reuse frozen N08 syscall/storage primitives
 * without editing the reference source. No forced/lazy umount or helper reboot. */
#define main n08_reference_main
#include "../procd-n08/n08-helper.c"
#undef main
#include <sched.h>
#include <sys/mman.h>

static double now(void) {
    struct timespec t;
    if(clock_gettime(CLOCK_MONOTONIC,&t))fail("clock");
    return t.tv_sec+t.tv_nsec/1e9;
}
static int op(const char *name,const char *path,int rc) {
    int e=rc<0?errno:0;
    printf("F07_OP %s %s rc=%d errno=%d\n",name,path,rc,e);
    return rc;
}
static void identify(const char *p) {
    struct stat s;
    if(stat(p,&s)) { printf("F07_STAT %s errno=%d\n",p,errno); return; }
    printf("F07_STAT %s dev=%u:%u ino=%llu rdev=%u:%u\n",p,
        major(s.st_dev),minor(s.st_dev),(unsigned long long)s.st_ino,
        major(s.st_rdev),minor(s.st_rdev));
}
static void all_fds(const char *base) {
    char p[256],q[512];
    snprintf(p,sizeof(p),"%s/fd",base);
    DIR *d=opendir(p);
    if(!d){printf("F07_FD_UNAVAILABLE %s errno=%d\n",base,errno);return;}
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
    if(!d){printf("F07_TASK_SCAN errno=%d\n",errno);return -1;}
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
        printf("F07_TASK pid=%ld ppid=%d kind=%d\n",n,parent,kind);
        show(p);
        if(stop_ask&&kind==1&&parent==1&&have_ask) {
            int fd=syscall(SYS_pidfd_open,(pid_t)n,0);
            if(fd>=0){
                struct stat s; int pp=-1;
                if(stat(p,&s)==0&&same(s,ask)&&task_kind(n,&pp)==1&&pp==1)
                    op("askfirst-TERM",p,syscall(SYS_pidfd_send_signal,fd,SIGTERM,NULL,0));
                close(fd);
            } else printf("F07_PIDFD_UNAVAILABLE pid=%ld errno=%d\n",n,errno);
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
    printf("F07_TASK_RESIDUAL=%d\n",count);return count;
}
static void snapshot(const char *label,int detailed) {
    double start=now();
    printf("===== F07 %s BEGIN monotonic=%.3f =====\n",label,start);
    dump("/proc/1/status");dump("/proc/1/maps");dump("/proc/1/mountinfo");
    dump("/proc/1/smaps_rollup");dump("/proc/meminfo");
    identify("/proc/1/exe");identify("/proc/1/root");identify("/proc/1/cwd");
    all_fds("/proc/1");
    if(detailed)tasks(1,0);
    printf("===== F07 %s END elapsed=%.3f =====\n",label,now()-start);
}
/* Independent isolated mount-namespace experiment. Synthetic mappings and
 * deleted shared memory, not live PID1 or actual storage. */
static int probe(void) {
    if(op("unshare","mnt",unshare(CLONE_NEWNS)))return 1;
    if(op("private","/",mount(NULL,"/",NULL,MS_REC|MS_PRIVATE,NULL)))return 1;
    const char *base="/.f07/probe",*a="/.f07/probe/source",*b="/.f07/probe/target";
    md(base);md(a);md(b);
    mnt("tmpfs",a,"tmpfs",0,"size=1m");
    const char *file="/.f07/probe/source/object",*alias="/.f07/probe/alias",*moved="/.f07/probe/moved";
    int fd=open(file,O_CREAT|O_RDWR|O_CLOEXEC,0600);need(fd>=0,"probe file");
    need(ftruncate(fd,4096)==0,"probe size");close(fd);
    fd=open(alias,O_CREAT|O_WRONLY|O_CLOEXEC,0600);need(fd>=0,"alias");close(fd);
    fd=open(moved,O_CREAT|O_WRONLY|O_CLOEXEC,0600);need(fd>=0,"moved");close(fd);
    mnt(file,alias,NULL,MS_BIND,NULL);
    fd=open(alias,O_RDWR|O_CLOEXEC);need(fd>=0,"mapped fd");
    char *map=mmap(NULL,4096,PROT_READ|PROT_WRITE,MAP_SHARED,fd,0);
    need(map!=MAP_FAILED,"probe mmap");map[0]='Q';close(fd);
    int urc=op("normal-umount-mapped",alias,umount2(alias,0));
    /* If ordinary unmount succeeded, record it; do not assume EBUSY. */
    if(urc<0)op("move-mapped-bind",alias,mount(alias,moved,NULL,MS_MOVE,NULL));
    printf("F07_PROBE_MAPPED_BYTE=%d\n",map[0]);
    dump("/proc/self/maps");dump("/proc/self/mountinfo");
    munmap(map,4096);
    op("umount-moved",moved,umount2(moved,0));
    op("umount-alias",alias,umount2(alias,0));
    fd=open("/.f07/probe/source/shm",O_CREAT|O_RDWR|O_CLOEXEC,0600);
    need(fd>=0,"probe shm");need(ftruncate(fd,4096)==0,"shm size");
    map=mmap(NULL,4096,PROT_READ|PROT_WRITE,MAP_SHARED,fd,0);need(map!=MAP_FAILED,"shm map");
    map[0]='S';need(unlink("/.f07/probe/source/shm")==0,"unlink shm");
    char path[128];fd_path(fd,path,sizeof(path));dump(path);
    op("move-deleted-shm-mount",a,mount(a,b,NULL,MS_MOVE,NULL));dump(path);
    printf("F07_PROBE_DELETED_SHM_BYTE=%d\n",map[0]);
    munmap(map,4096);close(fd);op("umount-shm",b,umount2(b,0));
    /* Namespace ends with this process; no change to live guest mounts. */
    return 0;
}
static int rpc(const char *method,const char *name) {
    char arg[128];snprintf(arg,sizeof(arg),"{\"name\":\"%s\"}",name);
    pid_t p=fork();if(p<0)return -1;
    if(p==0){execl("/bin/ubus","ubus","-t","1","call","service",method,arg,(char*)NULL);_exit(127);}
    int status;pid_t w;
    do{w=waitpid(p,&status,0);}while(w<0&&errno==EINTR);
    int rc=w==p&&WIFEXITED(status)?WEXITSTATUS(status):-1;
    printf("F07_RPC %s %s rc=%d\n",method,name,rc);return rc;
}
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
    printf("F07_EXIT_BLOCKED reason=%s\n",reason);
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
            printf("F07_NONRAM_MAP %s",line);valid=0;
        }
    }
    if(ferror(f))valid=0;
    fclose(f);printf("F07_FILE_MAPS=%d admissible=%d\n",count,valid);return valid&&count;
}
static int native_exit(const char *mode) {
    double start=now();
    if(strcmp(mode,"R01")&&strcmp(mode,"R02")&&strcmp(mode,"R03"))return 2;
    /* Require the private laboratory command line and exact storage layout. */
    FILE *f=fopen("/proc/cmdline","r");char cmd[2048];
    if(!f)return 2;
    int readok=fgets(cmd,sizeof(cmd),f)!=NULL;fclose(f);
    if(!readok||!strstr(cmd,"rdinit=/init")||!strstr(cmd,"console=ttyAMA0"))return 2;
    struct stat m=sid("/.f07"),old=sid("/"),tmp=sid("/tmp"),exe=sid("/proc/1/exe");
    if(m.st_dev==old.st_dev||exe.st_dev!=m.st_dev||!ram_maps(m.st_dev,tmp.st_dev))return blocked("PID1 residency");
    if(!same(sid("/proc/1/root"),old)||!same(sid("/proc/1/cwd"),old))return blocked("PID1 root/cwd");
    mount_mode("/boot","vfat","rw");mount_mode("/rom","squashfs","ro");mount_mode("/overlay","ext4","rw");
    close_extra();snapshot("T07_K90_ENTRY",1);
    /* Fixed names from the observed full-rootfs service list, not a kill-all.
     * Remove event producers and triggers before the bus itself. */
    const char *services[]={"network","sysntpd","packet_steering","dropbear","firewall","log","urngd","cron","gpio_switch","system","ubihealthd","urandom_seed"};
    for(size_t i=0;i<sizeof(services)/sizeof(services[0]);i++){
        if(now()-start>6.0)return blocked("RPC time budget");
        rpc("delete",services[i]);
    }
    rpc("list","ubus");rpc("delete","ubus");
    if(now()-start>8.0)return blocked("ubus time budget");
    /* Moving /dev makes the old console path unavailable to the native
     * askfirst respawn check. Keep the actual console mount/FD intact. */
    if(move_one("/dev","/.f07/live-dev",0))return blocked("dev move");
    tasks(0,1);
    double quiet=0;
    while(now()-start<10.0){
        int count=tasks(0,0);double t=now();
        if(count==0){if(!quiet)quiet=t;if(t-quiet>=1.2)break;}else quiet=0;
        usleep(200000);
    }
    if(!quiet||now()-quiet<1.2)return blocked("remaining userspace");
    /* Record exact FD/map continuity before the remaining mount moves. */
    char *before=maps();
    struct stat console[3];int ids[3];char path[256];
    for(int i=0;i<3;i++){
        snprintf(path,sizeof(path),"/proc/1/fd/%d",i);console[i]=sid(path);
        snprintf(path,sizeof(path),"/proc/1/fdinfo/%d",i);ids[i]=mount_id(path);
    }
    if(move_one("/tmp","/.f07/tmp",0)||move_one("/sys","/.f07/live-sys",0)||
       move_one("/boot","/.f07/storage/boot",0)||move_one("/rom","/.f07/storage/rom",0)||
       move_one("/overlay","/.f07/storage/upper",0)) {free(before);return blocked("mount move");}
    /* Keep live /proc until last; retained proc under management root stays accessible. */
    if(strcmp(mode,"R01")){
        md("/.f07/kept-elf");
        FILE *list=fopen("/.f07/f07/objects","r");
        if(!list){free(before);return blocked("object list");}
        char obj[128];int n=0,err=0;
        while(fgets(obj,sizeof(obj),list)){
            obj[strcspn(obj,"\n")]=0;
            if(!strcmp(mode,"R03")&&strcmp(obj,"sbin/init")&&strcmp(obj,"sbin/procd")&&strcmp(obj,"lib/libc.so"))continue;
            char src[160],dst[160];snprintf(src,sizeof(src),"/%s",obj);snprintf(dst,sizeof(dst),"/.f07/kept-elf/%02d",n++);
            if(move_one(src,dst,1)){err=1;break;}
        }
        fclose(list);
        if(err){free(before);return blocked("ELF mount move");}
    }
    if(tasks(0,0)!=0||now()-start>11.0){free(before);return blocked("late residual or budget");}
    if(move_one("/proc","/.f07/live-proc",0)){free(before);return blocked("proc move");}
    if(chdir("/.f07")||syscall(SYS_pivot_root,".","sysroot")){
        int e=errno;
        op("rollback-chdir","/",chdir("/"));
        printf("F07_PIVOT errno=%d\n",e);
        free(before);
        return blocked("reverse pivot");
    }
    /* From this point no rollback or force fallback. Original procd owns reboot. */
    need(chdir("/")==0,"post pivot cwd");
    puts("F07_REVERSE_PIVOT");
    need(same(sid("/proc/1/root"),m)&&same(sid("/proc/1/cwd"),m),"PID1 root/cwd continuity");
    for(int i=0;i<3;i++){
        snprintf(path,sizeof(path),"/proc/1/fd/%d",i);need(same(sid(path),console[i]),"console inode");
        snprintf(path,sizeof(path),"/proc/1/fdinfo/%d",i);need(mount_id(path)==ids[i],"console mount ID");
    }
    char *after=maps();need(!strcmp(before,after)&&same(exe,sid("/proc/1/exe")),"PID1 file maps continuity");
    free(before);free(after);
    puts("F07_MAPS_AND_CONSOLE_CONTINUOUS");
    snapshot("T08_REVERSE_PIVOT",0);
    sync();remount_ro("/sysroot","overlay");remount_ro("/storage/upper","ext4");
    un("/sysroot");mount_absent("/sysroot");
    puts("F07_OLDROOT_RELEASED");
    un("/storage/rom");detach_loop("/dev/loop0","/storage/boot/openwrt/pogowrt.squashfs","ro");
    un("/storage/upper");detach_loop("/dev/loop1","/storage/boot/openwrt/overlay.img","rw");
    remount_ro("/storage/boot","vfat");un("/storage/boot");
    mount_absent("/storage");detached("/dev/loop0");detached("/dev/loop1");
    snapshot("T09_STORAGE_RELEASED",0);
    printf("F07_NATIVE_K_RETURN elapsed=%.3f\n",now()-start);
    return 0;
}
int main(int argc,char **argv) {
    setvbuf(stdout,NULL,_IONBF,0);
    if(argc==2&&!strcmp(argv[1],"probe"))return probe();
    if(argc==3&&!strcmp(argv[1],"snapshot")){snapshot(argv[2],1);return 0;}
    if(argc==3&&!strcmp(argv[1],"exit"))return native_exit(argv[2]);
    return 2;
}
