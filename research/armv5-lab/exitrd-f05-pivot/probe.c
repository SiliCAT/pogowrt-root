/* F05.08.03: isolated mount topology probe, no writable disk and no procd.
 * NESTED=0: original /mnt as put_old; NESTED=1: RAM child of original /mnt.
 */
#define _GNU_SOURCE
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/reboot.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <errno.h>
#include <string.h>
#include <dirent.h>

static void need(int ok,const char *what){
    if(ok)return;
    fprintf(stderr,"PIVOT_PROBE_FAIL %s errno=%d (%s)\n",what,errno,strerror(errno));
    reboot(RB_POWER_OFF);
    for(;;)pause();
}
static void md(const char *p){need(mkdir(p,0755)==0,p);}
static struct stat st(const char *p){struct stat s;need(lstat(p,&s)==0,p);return s;}
static int same(struct stat a,struct stat b){return a.st_dev==b.st_dev&&a.st_ino==b.st_ino;}
static void absent(const char *p){struct stat s;errno=0;need(lstat(p,&s)<0&&errno==ENOENT,p);}
static void dump(const char *phase,const char *path){
    printf("PIVOT_PROBE_MOUNTS %s\n",phase);
    FILE *f=fopen(path,"r");need(f!=NULL,path);char line[4096];
    while(fgets(line,sizeof(line),f))fputs(line,stdout);
    need(!ferror(f),"mountinfo read");fclose(f);
}
static void copy_self(void){
    int in=open("/init",O_RDONLY),out=open("/m/probe",O_CREAT|O_EXCL|O_WRONLY,0755);
    need(in>=0&&out>=0,"copy self open");char buf[16384];ssize_t n;
    while((n=read(in,buf,sizeof(buf)))>0){
        ssize_t off=0;
        while(off<n){ssize_t k=write(out,buf+off,(size_t)(n-off));need(k>0,"copy write");off+=k;}
    }
    need(n==0&&close(in)==0&&close(out)==0,"copy close");
}
int main(int argc,char **argv){
    (void)argv;
    setvbuf(stdout,NULL,_IONBF,0);
    need(getpid()==1,"PID1");
    if(argc==1){
        md("/m");
        need(mount("tmpfs","/m","tmpfs",0,"mode=0755,size=8m")==0,"management tmpfs");
        copy_self();
        need(chdir("/m")==0,"chdir M");
        need(mount("/m","/",NULL,MS_MOVE,NULL)==0,"move M root");
        need(chroot(".")==0&&chdir("/")==0,"management chroot");
        execl("/probe","probe","management",(char*)NULL);
        need(0,"exec management");
    }
    need(argc==2,"stage");
    need(mount(NULL,"/",NULL,MS_REC|MS_PRIVATE,NULL)==0,"private mount tree");
    md("/dev");md("/proc");md("/sysroot");
    need(mount("devtmpfs","/dev","devtmpfs",0,NULL)==0,"devtmpfs");
    need(mount("proc","/proc","proc",0,NULL)==0,"proc");
    for(int i=0;i<30&&access("/dev/sda",F_OK)!=0;i++)sleep(1);
    need(S_ISBLK(st("/dev/sda").st_mode),"raw rootfs device");
    need(mount("/dev/sda","/sysroot","squashfs",MS_RDONLY,NULL)==0,"frozen SquashFS RO");
    struct stat management=st("/"),live=st("/sysroot"),anchor=st("/sysroot/mnt");
    need(S_ISDIR(anchor.st_mode),"original /mnt directory");
    absent("/sysroot/.exitrd");absent("/sysroot/boot");
    /* Verify the native anchor is actually empty before covering it. */
    {
        /* open /mnt and use the kernel directory API via libc. */
        DIR *d=opendir("/sysroot/mnt");need(d!=NULL,"open anchor");
        struct dirent *e;errno=0;
        while((e=readdir(d)))need(!strcmp(e->d_name,".")||!strcmp(e->d_name,".."),"anchor nonempty");
        need(errno==0,"read anchor");closedir(d);
    }
    const char *landing=NESTED?"/mnt/exitrd":"/mnt";
    const char *putold=NESTED?"/sysroot/mnt/exitrd":"/sysroot/mnt";
    if(NESTED){
        need(mount("tmpfs","/sysroot/mnt","tmpfs",0,"mode=0755,size=1m")==0,"transient anchor");
        md("/sysroot/mnt/exitrd");md("/sysroot/mnt/boot");
        puts("PIVOT_PROBE_RAM_CHILDREN_READY");
    }
    dump("before","/proc/self/mountinfo");
    need(syscall(SYS_pivot_root,"/sysroot",putold)==0,"forward pivot");
    need(chdir("/")==0&&same(st("/"),live)&&same(st(landing),management),"forward identity");
    puts("PIVOT_PROBE_FORWARD_OK");
    dump("forward",NESTED?"/mnt/exitrd/proc/self/mountinfo":"/mnt/proc/self/mountinfo");
    need(chdir(landing)==0,"reverse chdir");
    need(syscall(SYS_pivot_root,".","sysroot")==0,"reverse pivot");
    need(chdir("/")==0&&same(st("/"),management)&&same(st("/sysroot"),live),"reverse identity");
    puts("PIVOT_PROBE_REVERSE_OK");
    dump("reverse","/proc/self/mountinfo");
    if(NESTED){
        need(umount("/sysroot/mnt")==0,"normal transient unmount");
        puts("PIVOT_PROBE_TRANSIENT_UNMOUNTED");
    }
    need(same(st("/sysroot/mnt"),anchor),"original anchor identity");
    absent("/sysroot/.exitrd");absent("/sysroot/boot");
    need(umount("/sysroot")==0,"normal live unmount");
    puts("PIVOT_PROBE_LIVE_UNMOUNTED");
    dump("released","/proc/self/mountinfo");
    puts("PIVOT_PROBE_GATE=PASS");
    reboot(RB_AUTOBOOT);
    for(;;)pause();
}
