/* N07: isolated mechanisms and native procd reverse-pivot, real ARM guest. */
#define _GNU_SOURCE
#define _FILE_OFFSET_BITS 64
#include <sys/mount.h>
#include <sys/syscall.h>
#include <sys/inotify.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/sysmacros.h>
#include <fcntl.h>
#include <unistd.h>
#include <signal.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <time.h>
#include <ftw.h>

static void fail(const char *s) {
    int e=errno;
    fprintf(stderr,"N07_FAILED=%s errno=%d (%s)\n",s,e,strerror(e));
    exit(1);
}
static void need(int ok,const char *s) { if (!ok) fail(s); }
static void md(const char *p) { if (mkdir(p,0755) && errno!=EEXIST) fail(p); }
static void mnt(const char *src,const char *dst,const char *fs,unsigned long flags,const char *opt) {
    if (mount(src,dst,fs,flags,opt)) fail(dst);
}
static void un(const char *p) { if (umount2(p,0)) fail(p); }
static void busy(const char *p) {
    errno=0;
    int rc=umount2(p,0), e=errno;
    printf("UMOUNT_CONTROL=%s rc=%d errno=%d\n",p,rc,e);
    need(rc==-1 && e==EBUSY,"expected EBUSY");
}
static struct stat sid(const char *p) { struct stat s; if(stat(p,&s)) fail(p); return s; }
static int same(struct stat a,struct stat b) { return a.st_dev==b.st_dev && a.st_ino==b.st_ino; }
static void show(const char *p) {
    char b[4096]; ssize_t n=readlink(p,b,sizeof(b)-1);
    if(n>=0){ b[n]=0; printf("LINK=%s -> %s\n",p,b); }
    else printf("LINK_UNAVAILABLE=%s errno=%d\n",p,errno);
}
static void dump(const char *p) {
    FILE *f=fopen(p,"r"); char b[8192];
    printf("===== %s =====\n",p);
    if(!f){printf("UNAVAILABLE=%d\n",errno);return;}
    while(fgets(b,sizeof(b),f)) fputs(b,stdout);
    fclose(f);
}
static void close_extra(void) {
    DIR *d=opendir("/proc/self/fd"); if(!d) fail("fd directory");
    int keep=dirfd(d); struct dirent *e;
    while((e=readdir(d))) {
        char *end; long n=strtol(e->d_name,&end,10);
        if(*end==0 && n>=3 && n!=keep) close((int)n);
    }
    closedir(d);
}
static int mount_id(const char *p) {
    FILE *f=fopen(p,"r"); if(!f) fail(p);
    char b[1024]; int n=-1;
    while(fgets(b,sizeof(b),f)) if(sscanf(b,"mnt_id: %d",&n)==1) break;
    fclose(f); need(n>0,"mount ID"); return n;
}
static void fd_path(int fd,char *p,size_t size) { snprintf(p,size,"/proc/self/fdinfo/%d",fd); }
static void mechanisms(void) {
    md("/probe"); md("/probe/lower"); md("/probe/upperfs"); md("/probe/merged");
    mnt("tmpfs","/probe/lower","tmpfs",0,"size=1m");
    mnt("tmpfs","/probe/upperfs","tmpfs",0,"size=1m");
    md("/probe/lower/watch"); md("/probe/upperfs/u"); md("/probe/upperfs/w");
    mnt("overlay","/probe/merged","overlay",0,"lowerdir=/probe/lower,upperdir=/probe/upperfs/u,workdir=/probe/upperfs/w");
    int w=inotify_init1(IN_NONBLOCK|IN_CLOEXEC); need(w>=0,"inotify_init");
    int wd=inotify_add_watch(w,"/probe/merged/watch",IN_CREATE|IN_DELETE|IN_MOVED_FROM|IN_MOVED_TO);
    need(wd>=0,"inotify_add_watch");
    char p[128]; fd_path(w,p,sizeof(p)); dump(p);
    int hold=open("/probe/merged/watch",O_RDONLY|O_DIRECTORY|O_CLOEXEC);
    need(hold>=0,"open directory control");
    busy("/probe/merged"); close(hold);
    un("/probe/merged");
    puts("N07_WATCH_ONLY_UMOUNT=YES");
    int seen_unmount=0,seen_ignored=0;
    char buf[4096] __attribute__((aligned(__alignof__(struct inotify_event))));
    for(int i=0;i<20 && !(seen_unmount&&seen_ignored);i++){
        ssize_t n=read(w,buf,sizeof(buf));
        if(n<0){need(errno==EAGAIN||errno==EINTR,"read inotify");usleep(10000);continue;}
        for(size_t off=0;off<(size_t)n;){
            struct inotify_event *ev=(void *)(buf+off);
            printf("WATCH_EVENT wd=%d mask=0x%x\n",ev->wd,ev->mask);
            if(ev->wd==wd && (ev->mask&IN_UNMOUNT))seen_unmount=1;
            if(ev->wd==wd && (ev->mask&IN_IGNORED))seen_ignored=1;
            off+=sizeof(*ev)+ev->len;
        }
    }
    printf("N07_WATCH_EVENTS unmount=%d ignored=%d\n",seen_unmount,seen_ignored);
    dump(p); close(w); un("/probe/upperfs"); un("/probe/lower");
    md("/probe/dev"); md("/probe/kept");
    mnt("tmpfs","/probe/dev","tmpfs",0,"size=1m");
    md("/probe/dev/pts"); mnt("devpts","/probe/dev/pts","devpts",0,"newinstance,mode=600");
    need(mknod("/probe/dev/console",S_IFCHR|0600,makedev(5,1))==0,"mknod console");
    int con=open("/probe/dev/console",O_WRONLY|O_NOCTTY|O_CLOEXEC);
    need(con>=0,"open console"); fd_path(con,p,sizeof(p));
    int before=mount_id(p); struct stat st=sid("/probe/dev/console");
    mnt("/probe/dev","/probe/kept",NULL,MS_MOVE,NULL);
    need(mount_id(p)==before && same(st,sid("/probe/kept/console")),"console identity after move");
    char l[128]; snprintf(l,sizeof(l),"/proc/self/fd/%d",con); show(l); dump(p);
    dump("/proc/self/mountinfo");
    un("/probe/kept/pts"); busy("/probe/kept"); close(con); un("/probe/kept");
    puts("N07_CONSOLE_MOVE_CONTROL=YES");
    puts("N07_MECHANISMS_COMPLETE=YES");
}
/* Map fingerprints exclude changing path strings, include address/perms/offset/dev/inode. */
static char *maps(void) {
    FILE *f=fopen("/proc/1/maps","r"); need(f!=NULL,"maps");
    char *s=NULL; size_t size=0; FILE *out=open_memstream(&s,&size); need(out!=NULL,"memstream");
    char l[8192],a[64],perms[16],off[32],dev[32]; unsigned long long ino;
    while(fgets(l,sizeof(l),f)){
        need(sscanf(l,"%63s %15s %31s %31s %llu",a,perms,off,dev,&ino)==5,"maps fields");
        if(ino) fprintf(out,"%s %s %s %s %llu\n",a,perms,off,dev,ino);
    }
    need(!ferror(f),"maps read"); fclose(f); need(fclose(out)==0 && size>0,"maps snapshot");
    return s;
}
static void pid1(void) {
    show("/proc/1/exe"); show("/proc/1/root"); show("/proc/1/cwd");
    dump("/proc/1/stat"); dump("/proc/1/maps"); dump("/proc/1/mountinfo");
    DIR *d=opendir("/proc/1/fd"); need(d!=NULL,"PID1 fd directory");
    struct dirent *e; char p[256];
    while((e=readdir(d))){
        if(e->d_name[0]=='.')continue;
        snprintf(p,sizeof(p),"/proc/1/fd/%.32s",e->d_name);show(p);
        snprintf(p,sizeof(p),"/proc/1/fdinfo/%.32s",e->d_name);dump(p);
    }
    closedir(d);
}
/* Resolve observed inotify identities without following symlinks or crossing mounts.
 * Missing matches are observations, never a reason to alter procd. */
static struct watch_id { unsigned long long ino; dev_t dev; int fd; unsigned wd; int hits; } watches[64];
static size_t watch_count;
static int watch_walk(const char *p,const struct stat *st,int type,struct FTW *ctx) {
    (void)ctx;
    if(type==FTW_NS||type==FTW_DNR)return 0;
    for(size_t i=0;i<watch_count;i++){
        struct watch_id *w=&watches[i];
        if(st->st_dev==w->dev && (unsigned long long)st->st_ino==w->ino){
            printf("N07_WATCH_PATH fd=%d wd=%u dev=%u:%u ino=%llu path=%s\n",
                w->fd,w->wd,major(w->dev),minor(w->dev),w->ino,p);
            w->hits++;
        }
    }
    return 0;
}
static void watch_targets(void) {
    DIR *d=opendir("/proc/1/fdinfo");
    if(!d){printf("WATCH_SCAN_UNAVAILABLE errno=%d\n",errno);return;}
    struct dirent *e; char p[256],l[8192];
    while((e=readdir(d))){
        if(e->d_name[0]=='.')continue;
        snprintf(p,sizeof(p),"/proc/1/fdinfo/%.32s",e->d_name);
        FILE *f=fopen(p,"r");
        if(!f){printf("WATCH_FDINFO_UNAVAILABLE=%s errno=%d\n",p,errno);continue;}
        while(fgets(l,sizeof(l),f)){
            unsigned wd,dev; unsigned long long ino;
            if(sscanf(l,"inotify wd:%x ino:%llx sdev:%x",&wd,&ino,&dev)!=3)continue;
            if(watch_count==sizeof(watches)/sizeof(watches[0])){puts("WATCH_SCAN_LIMIT=64");break;}
            watches[watch_count++]=(struct watch_id){ino,makedev(dev>>20,dev&0xfffff),atoi(e->d_name),wd,0};
        }
        fclose(f);
    }
    closedir(d);
    if(watch_count && nftw("/",watch_walk,16,FTW_PHYS|FTW_MOUNT))
        printf("WATCH_WALK_UNAVAILABLE errno=%d\n",errno);
    for(size_t i=0;i<watch_count;i++)
        printf("N07_WATCH_SCAN fd=%d wd=%u matches=%d\n",watches[i].fd,watches[i].wd,watches[i].hits);
    printf("N07_WATCH_COUNT=%zu\n",watch_count);
}
static void procs(void) {
    DIR *d=opendir("/proc"); need(d!=NULL,"proc directory"); struct dirent *e;
    while((e=readdir(d))){
        char *end; long n=strtol(e->d_name,&end,10);
        if(*end||n<=0)continue;
        char p[128]; snprintf(p,sizeof(p),"/proc/%ld/exe",n);
        if(access(p,F_OK)) { /* Kernel threads and exiting tasks lack a resolvable exe. */
            printf("PROCESS_EXE_UNAVAILABLE pid=%ld errno=%d\n",n,errno); continue;
        }
        show(p);
        snprintf(p,sizeof(p),"/proc/%ld/root",n);show(p);
        snprintf(p,sizeof(p),"/proc/%ld/cwd",n);show(p);
    }
    closedir(d);
}
static void mount_absent(const char *path) {
    FILE *f=fopen("/proc/self/mountinfo","r"); need(f!=NULL,"mountinfo");
    char l[8192],p[512]; int count=0;
    while(fgets(l,sizeof(l),f)){
        if(sscanf(l,"%*d %*d %*s %*s %511s",p)==1 &&
          (!strcmp(p,path)||(!strncmp(p,path,strlen(path))&&p[strlen(path)]=='/')))count++;
    }
    fclose(f); need(count==0,"old-root mounts remain");
}
static void native(const char *mode,const char *ubus_pid) {
    int ram=!strcmp(mode,"B"); need(ram||!strcmp(mode,"A"),"native mode");
    char *end; long ub=strtol(ubus_pid,&end,10); need(*end==0&&ub>1&&ub<2147483647,"ubusd pid");
    int con=open("/.lab-runtime/dev/console",O_WRONLY|O_NOCTTY); need(con>=0,"RAM console");
    need(dup2(con,1)==1&&dup2(con,2)==2,"redirect console"); if(con>2)close(con);
    close_extra();
    for(int i=0;i<100 && kill((pid_t)ub,0)==0;i++)usleep(10000);
    errno=0; need(kill((pid_t)ub,0)<0&&errno==ESRCH,"ubusd remains");
    puts("N07_UBUSD_STOPPED=YES");
    /* Both the audit idle process and K helper must be RAM executables now. */
    procs(); pid1();
    char *before=maps(); struct stat exe=sid("/proc/1/exe"), management=sid("/.lab-runtime");
    struct stat old=sid("/"); need(same(sid("/proc/1/root"),old)&&same(sid("/proc/1/cwd"),old),"pre-pivot root/cwd");
    if(ram) need(exe.st_dev==management.st_dev,"RAM PID1 executable");
    else need(exe.st_dev!=management.st_dev,"A PID1 executable");
    int console_ids[3]; struct stat console_stat[3];
    for(int i=0;i<3;i++){
        char p[128]; snprintf(p,sizeof(p),"/proc/1/fdinfo/%d",i); console_ids[i]=mount_id(p);
        snprintf(p,sizeof(p),"/proc/1/fd/%d",i); console_stat[i]=sid(p);
    }
    md("/.lab-runtime/live-dev");
    mnt("/dev","/.lab-runtime/live-dev",NULL,MS_MOVE,NULL);
    puts("N07_LIVE_DEV_MOVED=YES");
    need(chdir("/.lab-runtime")==0,"chdir RAM");
    need(syscall(SYS_pivot_root,".","sysroot")==0,"reverse pivot");
    need(chdir("/")==0,"chdir /");
    need(same(sid("/"),management)&&same(sid("/proc/1/root"),management)&&
         same(sid("/proc/1/cwd"),management),"post-pivot root/cwd");
    puts("N07_REVERSE_PIVOT=YES");
    for(int i=0;i<3;i++){
        char p[128]; snprintf(p,sizeof(p),"/proc/1/fdinfo/%d",i);
        need(mount_id(p)==console_ids[i],"console mount changed");
        snprintf(p,sizeof(p),"/proc/1/fd/%d",i); need(same(sid(p),console_stat[i]),"console inode changed");show(p);
    }
    puts("N07_PID1_CONSOLE_CONTINUOUS=YES");
    un("/sysroot/proc"); un("/sysroot/sys"); un("/sysroot/tmp");
    procs(); dump("/proc/self/mountinfo");
    errno=0; int rc=umount2("/sysroot",0),err=errno;
    printf("N07_OLDROOT_UMOUNT rc=%d errno=%d\n",rc,err);
    if(ram){
        if(rc) {errno=err;procs();pid1();fail("normal oldroot unmount");}
        mount_absent("/sysroot");
        puts("N07_OLDROOT_RELEASED=YES");
    } else {
        need(rc==-1&&err==EBUSY,"A expected EBUSY");
        puts("N07_NEGATIVE_OLDROOT_BUSY=YES");
    }
    char *after=maps(); need(!strcmp(before,after)&&same(exe,sid("/proc/1/exe")),"PID1 mapped identity changed");
    free(before);free(after);
    puts("N07_PID1_MAPS_CONTINUOUS=YES");
    pid1(); dump("/proc/self/mountinfo");
    puts("N07_NATIVE_K_COMPLETE=YES");
    /* Return to the original procd runqueue. Never invoke reboot here. */
}
int main(int argc,char **argv) {
    setvbuf(stdout,NULL,_IONBF,0);
    if(argc==2&&!strcmp(argv[1],"mechanisms")){mechanisms();return 0;}
    if(argc==2&&!strcmp(argv[1],"watch-targets")){watch_targets();return 0;}
    if(argc==2&&!strcmp(argv[1],"idle")){
        need(chdir("/")==0,"idle cwd");close_extra();
        puts("N07_IDLE_RAM=YES");need(kill(1,SIGTERM)==0,"signal procd");
        for(;;)pause();
    }
    if(argc==4&&!strcmp(argv[1],"native")){native(argv[2],argv[3]);return 0;}
    fail("arguments");return 1;
}
