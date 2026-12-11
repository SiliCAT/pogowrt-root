/* Actual ARM guest PID1 maps: exact ELF dev+inode comparison. */
#define _GNU_SOURCE
#define _FILE_OFFSET_BITS 64
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <unistd.h>
#include <dirent.h>
#include <errno.h>

static void need(int ok, const char *msg) {
    if (!ok) { fprintf(stderr, "audit-maps: %s\n", msg); exit(1); }
}
static struct stat id(const char *p) {
    struct stat st;
    if (stat(p,&st)) { perror(p); exit(1); }
    return st;
}
static int same(struct stat a, struct stat b) {
    return a.st_dev==b.st_dev && a.st_ino==b.st_ino;
}
static void report_id(const char *p) {
    struct stat st;
    if (stat(p,&st)) { printf("STAT_UNAVAILABLE=%s errno=%d\n",p,errno); return; }
    printf("STAT=%s dev=%u:%u ino=%llu mode=%o\n",p,major(st.st_dev),minor(st.st_dev),
           (unsigned long long)st.st_ino,(unsigned)st.st_mode);
}
int main(int argc, char **argv) {
    if (argc==3 && !strcmp(argv[1],"stat")) { report_id(argv[2]); return 0; }
    need(argc==2 && (!strcmp(argv[1],"A") || !strcmp(argv[1],"B")),"mode");
    int ram=!strcmp(argv[1],"B");
    static const char *const live[]={
        "/sbin/procd","/lib/libc.so","/lib/libubox.so.20260213",
        "/lib/libubus.so.20251202","/usr/lib/libjson-c.so.5.4.0",
        "/lib/libblobmsg_json.so.20260213","/lib/libjson_script.so.20260213",
        "/usr/lib/libudebug.so","/lib/libgcc_s.so.1"};
    static const char *const resident[]={
        "/sbin/procd","/lib/ld-musl-arm.so.1","/lib/libubox.so.20260213",
        "/lib/libubus.so.20251202","/lib/libjson-c.so.5",
        "/lib/libblobmsg_json.so.20260213","/lib/libjson_script.so.20260213",
        "/lib/libudebug.so","/lib/libgcc_s.so.1"};
    struct stat root=id("/"), runtime=id("/.lab-runtime");
    struct stat expected[9];
    int seen[9]={0};
    unsigned old_count=0, ram_count=0, other_count=0, unavailable=0;
    need(root.st_dev!=runtime.st_dev,"separate roots");
    for (int i=0;i<9;i++) {
        char p[256];
        snprintf(p,sizeof(p),"%s%s",ram?"/.lab-runtime":"",ram?resident[i]:live[i]);
        expected[i]=id(p);
        if (ram) need(expected[i].st_dev==runtime.st_dev,"expected RAM ELF source");
        printf("ELF_EXPECTED=%s dev=%u:%u ino=%llu\n",p,
               major(expected[i].st_dev),minor(expected[i].st_dev),
               (unsigned long long)expected[i].st_ino);
    }
    FILE *f=fopen("/proc/1/maps","r");
    need(f!=NULL,"maps");
    char line[8192];
    while (fgets(line,sizeof(line),f)) {
        unsigned maj,min;
        unsigned long long ino;
        char range[64], link[128], target[4096];
        need(sscanf(line,"%63s %*s %*s %x:%x %llu",range,&maj,&min,&ino)==4,"parse maps");
        if (!ino) continue;
        dev_t dev=makedev(maj,min);
        /* maps pads addresses to eight hex digits; map_files rejects leading zeroes. */
        unsigned long start, end;
        int consumed=0;
        need(sscanf(range,"%lx-%lx%n",&start,&end,&consumed)==2 &&
             range[consumed]=='\0' && start<end,"parse map range");
        snprintf(link,sizeof(link),"/proc/1/map_files/%lx-%lx",start,end);
        struct stat mapped;
        if (stat(link,&mapped)) {
            printf("MAP_STAT_UNAVAILABLE=%s errno=%d\n",range,errno);
            unavailable++;
            continue;
        }
        ssize_t n=readlink(link,target,sizeof(target)-1);
        if (n>=0) target[n]=0; else strcpy(target,"<unavailable>");
        printf("MAP_FILE=%s raw=%u:%u:%llu stat=%u:%u:%llu path=%s\n",range,maj,min,ino,
               major(mapped.st_dev),minor(mapped.st_dev),(unsigned long long)mapped.st_ino,target);
        if (mapped.st_dev==runtime.st_dev && !strncmp(target,"/.lab-runtime/",14)) ram_count++;
        else if (target[0]=='/' && strncmp(target,"/.lab-runtime/",14) &&
                 strncmp(target,"/memfd:",7) && strncmp(target,"/dev/",5) &&
                 strncmp(target,"/tmp/",5) && strncmp(target,"/SYSV",5)) old_count++;
        else other_count++;
        for (int i=0;i<9;i++) {
            if (same(mapped,expected[i])) {
                if (ram) need(dev==expected[i].st_dev && ino==(unsigned long long)expected[i].st_ino,
                              "RAM maps raw identity");
                seen[i]=1;
            }
        }
    }
    need(!ferror(f),"read maps"); fclose(f);
    printf("N_MAP_SEGMENTS_LIVE_PATH=%u RAM=%u OTHER=%u UNAVAILABLE=%u\n",old_count,ram_count,other_count,unavailable);
    int all=1;
    for (int i=0;i<9;i++) {
        printf("ELF_MAPPED=%s PRESENT=%d\n",ram?resident[i]:live[i],seen[i]);
        if (!seen[i]) all=0;
    }
    printf("N_EXPECTED_ELF_MAPPED=%s\n",all?"YES":"NO");
    struct stat exe=id("/proc/1/exe");
    printf("N_EXE_EXPECTED=%s\n",same(exe,expected[ram?1:0])?"YES":"NO");
    printf("N_PID1_ROOT_OVERLAY=%s\n",same(id("/proc/1/root"),root)?"YES":"NO");
    printf("N_PID1_CWD_ROOT=%s\n",same(id("/proc/1/cwd"),root)?"YES":"NO");
    /* Unexpected map and FD observations are not silently repaired. */
    need(all && same(exe,expected[ram?1:0]) && same(id("/proc/1/root"),root),"ELF/root identity");
    return 0;
}
