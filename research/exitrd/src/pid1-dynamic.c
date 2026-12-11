/* P03.06-D: dynamic RAM PID1, dlopen mapping control, no reboot or real watchdog. */
#define _GNU_SOURCE
#include <errno.h>
#include <dlfcn.h>
#include <sys/sysmacros.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <unistd.h>

static void need(int ok, const char *msg)
{
    if (!ok) {
        fprintf(stderr, "ASSERTION_FAILED=%s errno=%d (%s)\n", msg, errno, strerror(errno));
        exit(91);
    }
}
static struct stat identify(const char *path)
{
    struct stat s;
    need(stat(path, &s) == 0, path);
    return s;
}
static int same(struct stat a, struct stat b)
{
    return a.st_dev == b.st_dev && a.st_ino == b.st_ino;
}
static void send_byte(int fd)
{
    need(write(fd, "x", 1) == 1, "pipe write");
}
static void recv_byte(int fd)
{
    char b;
    need(read(fd, &b, 1) == 1 && b == 'x', "pipe read");
}
static void show(const char *path)
{
    char buf[4096];
    ssize_t n;
    int fd = open(path, O_RDONLY);
    need(fd >= 0, path);
    printf("===== %s =====\n", path);
    while ((n = read(fd, buf, sizeof(buf))) > 0)
        need(fwrite(buf, 1, (size_t)n, stdout) == (size_t)n, "log");
    need(n == 0, "read log");
    close(fd);
}
static void inspect_link(const char *path)
{
    char buf[4096];
    ssize_t n = readlink(path, buf, sizeof(buf)-1);
    need(n >= 0 && (size_t)n < sizeof(buf)-1, path);
    buf[n] = 0;
    printf("%s -> %s\n", path, buf);
}
/* Check actual file-backed mappings, not just visible path names.
 * All must reside on RAM, apart from the exact deliberately loaded old DSO.
 */
static void check_maps(const char *procpath, struct stat ram,
                       struct stat app, struct stat loader, struct stat libc,
                       struct stat plugin, int require_plugin, int allow_old)
{
    char line[8192];
    int a=0, l=0, b=0, p=0;
    FILE *f=fopen(procpath, "r");
    need(f != NULL, "open maps");
    while (fgets(line, sizeof(line), f)) {
        unsigned maj, min;
        unsigned long long ino;
        need(sscanf(line, "%*s %*s %*s %x:%x %llu", &maj, &min, &ino)==3, "parse maps");
        if (!ino) continue;
        dev_t dev=makedev(maj,min);
        int is_plugin = dev==plugin.st_dev && ino==(unsigned long long)plugin.st_ino;
        if (dev != ram.st_dev)
            need(allow_old && is_plugin, "unexpected non-RAM file mapping");
        if (dev==app.st_dev && ino==(unsigned long long)app.st_ino) a=1;
        if (dev==loader.st_dev && ino==(unsigned long long)loader.st_ino) l=1;
        if (dev==libc.st_dev && ino==(unsigned long long)libc.st_ino) b=1;
        if (is_plugin) p=1;
    }
    need(!ferror(f) && fclose(f)==0, "close maps");
    need(a && l && b && p==require_plugin, "required map identities");
    printf("MAP_IDENTITIES=APP:%d LOADER:%d LIBC:%d PLUGIN:%d OLD_ALLOWED:%d\n",a,l,b,p,allow_old);
}
int main(int argc, char **argv)
{
    int p[2], q[2], status, neg;
    pid_t child;
    struct stat old, ram, app, loader, libc, exe, plugin;
    void *handle;
    int (*value)(void);
    setvbuf(stdout, NULL, _IONBF, 0);
    need(argc==2 && (!strcmp(argv[1],"positive") || !strcmp(argv[1],"old-lib")), "mode");
    neg=!strcmp(argv[1],"old-lib");
    need(getpid()==1, "isolated PID1 only");
    need(close_range(3, ~0U, 0)==0, "close inherited FDs");
    need(chdir("/")==0, "initial cwd");
    old=identify("/");
    ram=identify("/exitrd");
    app=identify("/exitrd/bin/resident-dynamic");
    loader=identify("/exitrd/lib/ld-runtime.so");
    libc=identify("/exitrd/lib/libc.so.6");
    exe=identify("/exitrd/proc/1/exe");
    need(old.st_dev != ram.st_dev, "distinct root");
    need(same(exe,loader), "explicit loader /proc/exe");
    need(app.st_dev==ram.st_dev && loader.st_dev==ram.st_dev && libc.st_dev==ram.st_dev, "RAM file identities");
    plugin=identify(neg?"/lib/libprobe.so":"/exitrd/lib/libprobe.so");
    need(plugin.st_dev==(neg?old.st_dev:ram.st_dev), "plugin placement");
    printf("D_MODE=%s\nPID1_BEFORE=1\nEXPLICIT_RAM_LOADER=YES\n",argv[1]);
    inspect_link("/exitrd/proc/1/exe");
    check_maps("/exitrd/proc/1/maps",ram,app,loader,libc,plugin,0,0);
    show("/exitrd/proc/1/maps");
    need(pipe(p)==0 && pipe(q)==0, "pipes");
    child=fork();
    need(child>=0, "fork");
    if (child==0) {
        close(p[0]); close(q[1]);
        recv_byte(q[0]); /* parent has loaded its private DSO after fork */
        need(getpid()!=1, "worker not PID1");
        printf("PIVOT_CALLER_PID=%ld\n",(long)getpid());
        need(syscall(SYS_pivot_root,"/exitrd","/exitrd/oldroot")==0,"child pivot_root");
        need(chdir("/")==0,"worker cwd");
        printf("WORKER_PIVOT_ROOT=YES\n");
        send_byte(p[1]); recv_byte(q[0]);
        if (neg) {
            errno=0;
            int rc=umount2("/oldroot",0), e=errno;
            printf("HELD_DSO_UMOUNT_RC=%d ERRNO=%d\n",rc,e);
            need(rc==-1 && e==EBUSY,"old DSO negative control");
            send_byte(p[1]); recv_byte(q[0]);
        }
        need(umount2("/oldroot",0)==0,"ordinary oldroot umount");
        printf("OLDROOT_UNMOUNTED=YES\n");
        send_byte(p[1]); close(p[1]); close(q[0]);
        _exit(0);
    }
    close(p[1]); close(q[0]);
    handle=dlopen(neg?"/lib/libprobe.so":"/exitrd/lib/libprobe.so",RTLD_NOW|RTLD_LOCAL);
    if (!handle) fprintf(stderr,"dlopen: %s\n",dlerror());
    need(handle!=NULL,"dlopen probe");
    value=(int (*)(void))dlsym(handle,"probe_value");
    need(value!=NULL && value()==73,"call DSO");
    printf("DSO_CALL_BEFORE=73\n");
    check_maps("/exitrd/proc/1/maps",ram,app,loader,libc,plugin,1,neg);
    printf("DSO_ORIGIN=%s\n",neg?"OLDROOT":"RAM");
    show("/exitrd/proc/1/maps");
    send_byte(q[1]); recv_byte(p[0]);
    need(same(ram,identify("/")) && same(ram,identify(".")),"PID1 root cwd updated");
    need(same(ram,identify("/proc/1/root")) && same(ram,identify("/proc/1/cwd")),"proc root cwd");
    need(same(old,identify("/oldroot")),"old root identity");
    need(same(exe,identify("/proc/1/exe")),"same loader executable");
    printf("PID1_ROOT_CWD_UPDATED=YES\nPID1_RAM_EXE_SAME=YES\n");
    inspect_link("/proc/1/exe"); inspect_link("/proc/1/root"); inspect_link("/proc/1/cwd");
    check_maps("/proc/1/maps",ram,app,loader,libc,plugin,1,neg);
    show("/proc/1/maps");
    show("/proc/1/mountinfo");
    need(value()==73,"DSO usable after pivot");
    printf("DSO_CALL_AFTER_PIVOT=73\n");
    /* No old-root file descriptor may explain the negative result. */
    for (int i=0;i<32;i++) {
        char path[64];
        struct stat st;
        if (fcntl(i,F_GETFD)<0) continue;
        need(fstat(i,&st)==0 && st.st_dev!=old.st_dev,"no old-root FD");
        snprintf(path,sizeof(path),"/proc/1/fd/%d",i);
        inspect_link(path);
    }
    printf("NO_OLDROOT_FD=YES\n");
    send_byte(q[1]);
    if (neg) {
        recv_byte(p[0]);
        need(dlclose(handle)==0,"dlclose old DSO");
        handle=NULL;
        check_maps("/proc/1/maps",ram,app,loader,libc,plugin,0,0);
        show("/proc/1/maps");
        printf("OLDROOT_DSO_UNMAPPED=YES\n");
        send_byte(q[1]);
    }
    recv_byte(p[0]); close(p[0]); close(q[1]);
    need(waitpid(child,&status,0)==child && WIFEXITED(status) && WEXITSTATUS(status)==0,"worker exit");
    need(same(ram,identify("/")) && same(exe,identify("/proc/1/exe")),"PID1 still resident");
    need(!same(old,identify("/oldroot")),"old mount absent");
    check_maps("/proc/1/maps",ram,app,loader,libc,plugin,!neg,0);
    if (!neg) {
        need(value()==73,"RAM DSO callable after oldroot umount");
        printf("DSO_CALL_AFTER_UMOUNT=73\n");
        need(dlclose(handle)==0,"close RAM DSO");
    }
    printf("PID1_AFTER=1\nPID1_UNCHANGED=YES\nPID1_REEXECUTED=NO\n");
    show("/proc/1/maps");
    show("/proc/1/mountinfo");
    printf("D_CASE_COMPLETE=YES\n");
    return 0;
}
