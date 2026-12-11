/* Disposable QEMU scenario worker; only fixed lab paths. */
#define _GNU_SOURCE
#define _FILE_OFFSET_BITS 64
#include <sys/mount.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <signal.h>
#include <sched.h>
#include <time.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static volatile sig_atomic_t stopped;
static void stop(int sig){(void)sig;stopped=1;}
static double seconds(void){
    struct timespec t;
    if(clock_gettime(CLOCK_MONOTONIC,&t))return -1;
    return t.tv_sec+t.tv_nsec/1e9;
}
static int error(const char *s){fprintf(stderr,"F07_WORKER_ERROR %s errno=%d\n",s,errno);return 1;}
static int ready(const char *mode){
    int fd=open("/.f07/f07/worker-ready",O_CREAT|O_EXCL|O_WRONLY|O_CLOEXEC,0600);
    if(fd<0)return error("ready open");
    ssize_t n=write(fd,mode,strlen(mode));
    int rc=close(fd);
    if(n!=(ssize_t)strlen(mode)||rc)return error("ready write");
    printf("F07_WORKER_READY mode=%s pid=%ld t=%.3f\n",mode,(long)getpid(),seconds());
    return 0;
}
static int writer(void){
    int fd=open("/f07-write.bin",O_CREAT|O_TRUNC|O_RDWR|O_CLOEXEC,0600);
    if(fd<0)return error("writer open");
    unsigned char buf[4096];unsigned seq=0;
    if(ready("write")){close(fd);return 1;}
    while(!stopped){
        memset(buf,(unsigned char)(seq%251),sizeof(buf));
        ssize_t n=pwrite(fd,buf,sizeof(buf),(off_t)(seq%512)*sizeof(buf));
        if(n!=(ssize_t)sizeof(buf)){
            if(n<0&&errno==EINTR)continue;
            close(fd);return error("writer pwrite");
        }
        seq++;
        if(seq%16==0){
            double t=seconds();int rc=fdatasync(fd);
            printf("F07_WORKER_SYNC seq=%u rc=%d elapsed=%.3f\n",seq,rc,seconds()-t);
            if(rc&&errno!=EINTR){close(fd);return error("writer fdatasync");}
        }
        usleep(20000);
    }
    double t=seconds();
    printf("F07_WORKER_TERM seq=%u t=%.3f\n",seq,t);
    int rc;do{rc=fdatasync(fd);}while(rc&&errno==EINTR);
    int e=rc?errno:0,c=close(fd);
    printf("F07_WORKER_FINAL_SYNC seq=%u rc=%d errno=%d close=%d elapsed=%.3f\n",seq,rc,e,c,seconds()-t);
    return rc||c?1:0;
}
int main(int argc,char **argv){
    if(argc!=2)return 2;
    int con=open("/.f07/dev/console",O_WRONLY|O_NOCTTY|O_CLOEXEC);
    if(con<0)return error("console");
    if(dup2(con,1)<0||dup2(con,2)<0){close(con);return error("dup console");}
    if(con>2)close(con);
    setvbuf(stdout,NULL,_IONBF,0);
    struct sigaction sa={0};sa.sa_handler=stop;sigemptyset(&sa.sa_mask);
    if(sigaction(SIGTERM,&sa,NULL))return error("sigaction");
    const char *mode=argv[1];
    if(!strcmp(mode,"write"))return writer();
    if(!strcmp(mode,"delay")||!strcmp(mode,"extra")){
        if(ready(mode))return 1;
        while(!stopped)usleep(100000);
        double t=seconds();printf("F07_WORKER_TERM mode=%s t=%.3f\n",mode,t);
        unsigned left=!strcmp(mode,"delay")?3:1;
        while(left)left=sleep(left);
        printf("F07_WORKER_EXIT mode=%s elapsed=%.3f\n",mode,seconds()-t);
        return 0;
    }
    if(!strcmp(mode,"fd")){
        int fd=open("/f07-marker",O_RDONLY|O_CLOEXEC);
        if(fd<0)return error("held fd");
        if(ready(mode)){close(fd);return 1;}
        while(!stopped)usleep(100000);
        close(fd);return 0;
    }
    if(!strcmp(mode,"ns")){
        if(unshare(CLONE_NEWNS)||mount(NULL,"/",NULL,MS_REC|MS_PRIVATE,NULL))return error("namespace");
        if(ready(mode))return 1;
        while(!stopped)usleep(100000);
        return 0;
    }
    return 2;
}
