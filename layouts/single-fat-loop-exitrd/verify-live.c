/* F02c candidate identity verifier; static, no execution of live root binaries.
 * Trusted RAM reference and plan required; run before untrusted concurrent writers.
 * F: regular bytes+mode; L: literal symlink+mode; A: absent; D: directory or absent.
 * No mount, write, repair, signal, or reboot operations. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>
#include <limits.h>

static int component_ok(const char *s) {
    if(!*s||!strcmp(s,".")||!strcmp(s,".."))return 0;
    for(;*s;s++)if(!strchr("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.+-",*s))return 0;
    return 1;
}
/* Parent resolution is guest-root-relative and never follows symlinks. */
static int parent(int root,const char *path,char *leaf) {
    if(path[0]!='/'||strlen(path)>=PATH_MAX){errno=EINVAL;return -1;}
    char buf[PATH_MAX];strcpy(buf,path+1);
    int fd=fcntl(root,F_DUPFD_CLOEXEC,3);
    if(fd<0)return -1;
    char *s=buf,*q;
    while((q=strchr(s,'/'))){
        *q=0;
        if(!component_ok(s)){close(fd);errno=EINVAL;return -1;}
        int next=openat(fd,s,O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC);
        int e=errno;close(fd);
        if(next<0){errno=e;return -1;}
        fd=next;s=q+1;
    }
    if(!component_ok(s)){close(fd);errno=EINVAL;return -1;}
    strcpy(leaf,s);return fd;
}
static int read_full(int fd,unsigned char *b,size_t cap){
    size_t n=0;
    while(n<cap){
        ssize_t k=read(fd,b+n,cap-n);
        if(k<0&&errno==EINTR)continue;
        if(k<0)return -1;
        if(!k)break;
        n+=(size_t)k;
    }
    return (int)n;
}
static int compare_files(int a,int b){
    unsigned char x[8192],y[8192];
    for(;;){
        int n=read_full(a,x,sizeof(x)),m=read_full(b,y,sizeof(y));
        if(n<0||m<0)return -1;
        if(n!=m||memcmp(x,y,(size_t)n))return 0;
        if(!n)return 1;
    }
}
static int inspect(int live,int ref,char kind,unsigned mode,const char *path){
    char leaf[PATH_MAX],rleaf[PATH_MAX],x[PATH_MAX],y[PATH_MAX];
    int p=parent(live,path,leaf);
    if(p<0){
        int e=errno;
        printf("F02C_OBS path=%s kind=%c parent_errno=%d\n",path,kind,e);
        return (kind=='A'||kind=='D')&&e==ENOENT?0:1;
    }
    struct stat st;
    if(fstatat(p,leaf,&st,AT_SYMLINK_NOFOLLOW)){
        int e=errno;close(p);
        printf("F02C_OBS path=%s kind=%c stat_errno=%d\n",path,kind,e);
        return (kind=='A'||kind=='D')&&e==ENOENT?0:1;
    }
    unsigned actual=(unsigned)(st.st_mode&07777);
    printf("F02C_OBS path=%s kind=%c expected_mode=%o actual_mode=%o type=%o size=%lld ",path,kind,mode,actual,(unsigned)(st.st_mode&S_IFMT),(long long)st.st_size);
    if(kind=='A'){puts("present=1");close(p);return 1;}
    if(kind=='D'){puts("present=1");close(p);return !S_ISDIR(st.st_mode);}
    int r=parent(ref,path,rleaf);
    if(r<0){printf("reference_parent_errno=%d\n",errno);close(p);return 1;}
    struct stat rs;
    if(fstatat(r,rleaf,&rs,AT_SYMLINK_NOFOLLOW)){
        printf("reference_stat_errno=%d\n",errno);close(r);close(p);return 1;
    }
    int ok=0;
    if(kind=='L'&&S_ISLNK(st.st_mode)&&S_ISLNK(rs.st_mode)){
        ssize_t n=readlinkat(p,leaf,x,sizeof(x)-1),m=readlinkat(r,rleaf,y,sizeof(y)-1);
        if(n>=0&&m>=0&&n<(ssize_t)sizeof(x)-1&&m<(ssize_t)sizeof(y)-1){
            x[n]=0;y[m]=0;ok=n==m&&!memcmp(x,y,(size_t)n);
            printf("expected_link=%s actual_link=%s ",y,x);
        }else printf("readlink_unavailable ");
    }else if(kind=='F'&&S_ISREG(st.st_mode)&&S_ISREG(rs.st_mode)){
        int a=openat(p,leaf,O_RDONLY|O_NOFOLLOW|O_NONBLOCK|O_CLOEXEC);
        int b=openat(r,rleaf,O_RDONLY|O_NOFOLLOW|O_NONBLOCK|O_CLOEXEC);
        int eq=-1;
        if(a>=0&&b>=0)eq=compare_files(a,b);
        if(a>=0)close(a);
        if(b>=0)close(b);
        printf("expected_size=%lld bytes_equal=%d ",(long long)rs.st_size,eq);
        ok=eq==1;
    }else printf("type_difference=1 ");
    printf("reference_mode=%o\n",(unsigned)(rs.st_mode&07777));
    close(r);close(p);
    return !(ok&&actual==mode&&(unsigned)(rs.st_mode&07777)==mode);
}
int main(int argc,char **argv){
    if(argc!=4){fprintf(stderr,"usage: verify-live LIVE_ROOT RAM_REFERENCE PLAN\n");return 2;}
    int live=open(argv[1],O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC);
    int ref=open(argv[2],O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC);
    FILE *f=fopen(argv[3],"r");
    if(live<0||ref<0||!f){perror("verify inputs");return 2;}
    char line[PATH_MAX+64],path[PATH_MAX],kind,extra;
    unsigned mode,rows=0,differences=0,errors=0;
    while(fgets(line,sizeof(line),f)){
        if(!strchr(line,'\n')||sscanf(line," %c %o %4095s %c",&kind,&mode,path,&extra)!=3||!strchr("FLAD",kind)){
            fprintf(stderr,"F02C_PLAN_ERROR row=%u\n",rows+1);errors++;continue;
        }
        rows++;differences+=(unsigned)inspect(live,ref,kind,mode,path);
    }
    if(ferror(f))errors++;
    fclose(f);close(live);close(ref);
    printf("F02C_SUMMARY rows=%u differences=%u plan_errors=%u\n",rows,differences,errors);
    return errors||!rows?2:differences?1:0;
}
