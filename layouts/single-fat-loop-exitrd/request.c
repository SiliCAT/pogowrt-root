/* F05 explicit administrator request, disposable lab only.
 * Acknowledges exec handoff, NOT lock acquisition, completion, or release.
 * Never kills callers or other tasks; transaction convergence remains authoritative. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>
#include <sys/stat.h>
#include <signal.h>
#include <dirent.h>

static int eligible(void){
    if(getuid()!=0||geteuid()!=0)return 0;
    FILE *f=fopen("/proc/cmdline","r");char cmd[2048];
    if(!f)return 0;
    int ok=fgets(cmd,sizeof(cmd),f)!=NULL;fclose(f);
    return ok&&strstr(cmd,"rdinit=/init")&&strstr(cmd,"console=ttyAMA0")&&strstr(cmd,"exitrd.lab=1");
}
static void child_error(int fd){
    int e=errno;
    ssize_t n;
    do{n=write(fd,&e,sizeof(e));}while(n<0&&errno==EINTR);
    _exit(127);
}
static void close_inherited(int keep){
    DIR *d=opendir("/proc/self/fd");
    if(!d)child_error(keep);
    int dfd=dirfd(d);
    struct dirent *ent;
    while((ent=readdir(d))){
        char *end;long n=strtol(ent->d_name,&end,10);
        if(!*end&&n>=3&&n!=keep&&n!=dfd)close((int)n);
    }
    closedir(d);
}
int main(int argc,char **argv){
    if(argc!=2||strcmp(argv[1],"reboot")){
        fprintf(stderr,"usage: exitrd reboot (lab only; exit all live sessions)\n");return 2;
    }
    if(!eligible()){fprintf(stderr,"EXITRD_REQUEST_REFUSED lab/root guard\n");return 2;}
    /* No shell, no inherited SSH/stdout descriptors, no inherited cwd. */
    int pipefd[2];
    if(pipe2(pipefd,O_CLOEXEC)){perror("pipe2");return 1;}
    pid_t p=fork();
    if(p<0){perror("fork");return 1;}
    if(!p){
        close(pipefd[0]);
        int errfd=fcntl(pipefd[1],F_DUPFD_CLOEXEC,3);
        if(errfd<0)child_error(pipefd[1]);
        close(pipefd[1]);
        if(setsid()<0||chdir("/"))child_error(errfd);
        int in=open("/.exitrd/dev/null",O_RDONLY|O_CLOEXEC|O_NOFOLLOW);
        if(in<0)child_error(errfd);
        int out=open("/.exitrd/dev/console",O_WRONLY|O_NOCTTY|O_CLOEXEC|O_NOFOLLOW);
        if(out<0)child_error(errfd);
        struct stat st;
        if(fstat(out,&st))child_error(errfd);
        if(!S_ISCHR(st.st_mode)){errno=ENODEV;child_error(errfd);}
        if(dup2(in,0)<0||dup2(out,1)<0||dup2(out,2)<0)child_error(errfd);
        close_inherited(errfd);
        /* Use a small known environment rather than the caller's shell state. */
        char *const args[]={"exit-transaction","reboot",NULL};
        char *const env[]={"PATH=/bin:/sbin:/usr/bin:/usr/sbin","LC_ALL=C","HOME=/",NULL};
        execve("/.exitrd/exitrd/support/exit-transaction",args,env);
        child_error(errfd);
    }
    close(pipefd[1]);
    int e=0;ssize_t n;
    do{n=read(pipefd[0],&e,sizeof(e));}while(n<0&&errno==EINTR);
    close(pipefd[0]);
    if(n!=0){
        if(n==(ssize_t)sizeof(e))fprintf(stderr,"EXITRD_REQUEST_EXEC_ERROR errno=%d (%s)\n",e,strerror(e));
        else fprintf(stderr,"EXITRD_REQUEST_HANDOFF_UNCERTAIN\n");
        return 1;
    }
    printf("EXITRD_REQUEST_HANDOFF pid=%ld (exec pipe closed; inspect serial for lock/result)\n",(long)p);
    puts("Exit all live sessions now. No completion or lock acquisition is implied.");
    return 0;
}
