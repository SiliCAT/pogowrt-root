/* Private primitives adapted from frozen N08; used by transaction.c. */
#define _GNU_SOURCE
#define _FILE_OFFSET_BITS 64
#include <sys/mount.h>
#include <sys/syscall.h>
#include <sys/inotify.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <sys/ioctl.h>
#include <linux/loop.h>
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

static void record_failure(const char *,int);
static void fail(const char *s) {
    int e=errno;
    record_failure(s,e);
    fprintf(stderr,"EXITRD_FAILED=%s errno=%d (%s)\n",s,e,strerror(e));
    exit(1);
}
static void need(int ok,const char *s) { if (!ok) fail(s); }
static void md(const char *p) { if (mkdir(p,0755) && errno!=EEXIST) fail(p); }
static void un(const char *p) { if (umount2(p,0)) fail(p); }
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
static void mount_absent(const char *path) {
    FILE *f=fopen("/proc/self/mountinfo","r"); need(f!=NULL,"mountinfo");
    char l[8192],p[512]; int count=0;
    while(fgets(l,sizeof(l),f)){
        if(sscanf(l,"%*d %*d %*s %*s %511s",p)==1 &&
          (!strcmp(p,path)||(!strncmp(p,path,strlen(path))&&p[strlen(path)]=='/')))count++;
    }
    fclose(f); need(count==0,"old-root mounts remain");
}
static int option_is(const char *s,const char *mode) {
    return !strncmp(s,mode,strlen(mode)) &&
           (s[strlen(mode)]==',' || s[strlen(mode)]=='\0');
}
static void mount_mode(const char *path,const char *fs,const char *mode) {
    FILE *f=fopen("/proc/self/mountinfo","r"); need(f!=NULL,"mount mode info");
    char l[8192],p[512],vfs[512],type[64],src[512],super[4096]; int n=0,ok=0;
    while(fgets(l,sizeof(l),f)){
        if(sscanf(l,"%*d %*d %*s %*s %511s %511s",p,vfs)!=2||strcmp(p,path))continue;
        n++;
        char *sep=strstr(l," - ");
        if(sep && sscanf(sep+3,"%63s %511s %4095s",type,src,super)==3){
            printf("EXITRD_MOUNT_MODE path=%s fs=%s vfs=%s super=%s\n",p,type,vfs,super);
            if(!strcmp(type,fs)&&option_is(vfs,mode)&&option_is(super,mode))ok++;
        }
    }
    need(!ferror(f),"mountinfo read"); fclose(f);
    need(n==1&&ok==1,"mount mode mismatch");
}
static void remount_ro(const char *p,const char *fs) {
    if(mount(NULL,p,NULL,MS_REMOUNT|MS_RDONLY,NULL))fail(p);
    mount_mode(p,fs,"ro");
}
static void detached(const char *dev) {
    int fd=open(dev,O_RDONLY|O_CLOEXEC); need(fd>=0,"loop status open");
    struct loop_info64 info;
    errno=0; int rc=ioctl(fd,LOOP_GET_STATUS64,&info),e=errno; close(fd);
    printf("EXITRD_LOOP_STATUS dev=%s rc=%d errno=%d\n",dev,rc,e);
    need(rc==-1&&e==ENXIO,"loop still bound");
}
