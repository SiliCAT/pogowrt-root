/* Initial single-fat-loop-exitrd storage operations. No global detach/reboot.
 * Assumes loop/ext4/squashfs/overlay capabilities already available.
 * Fixed loop0/1 are layout resources, not a fixed boot disk identity. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <linux/loop.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

static void die(const char *msg){perror(msg);exit(1);}
static void require(int ok,const char *msg){
    if(!ok){fprintf(stderr,"EXITRD_STORAGE_ERROR %s\n",msg);exit(1);}
}
static int attach(const char *dev,const char *back,const char *mode){
    int ro=!strcmp(mode,"ro");
    require((!strcmp(dev,"/dev/loop0")&&ro)||
            (!strcmp(dev,"/dev/loop1")&&!strcmp(mode,"rw")),"loop role");
    int fd=open(dev,O_RDWR|O_CLOEXEC|O_NOFOLLOW);
    if(fd<0)die(dev);
    struct stat ds,bs;
    if(fstat(fd,&ds))die("loop stat");
    require(S_ISBLK(ds.st_mode),"loop not block");
    struct loop_info64 info={0};
    int rc=ioctl(fd,LOOP_GET_STATUS64,&info);
    require(rc<0&&errno==ENXIO,"loop already bound or unavailable");
    int b=open(back,(ro?O_RDONLY:O_RDWR)|O_CLOEXEC|O_NOFOLLOW);
    if(b<0)die(back);
    if(fstat(b,&bs))die("backing stat");
    require(S_ISREG(bs.st_mode)&&bs.st_size>0,"backing not nonempty regular");
    require(bs.st_size%(ro?4096:512)==0,"backing alignment");
    struct loop_config cfg={0};
    cfg.fd=(unsigned int)b;
    cfg.info.lo_flags=ro?LO_FLAGS_READ_ONLY:0;
    snprintf((char *)cfg.info.lo_file_name,LO_NAME_SIZE,"%s",back);
    if(ioctl(fd,LOOP_CONFIGURE,&cfg))die("LOOP_CONFIGURE");
    if(ioctl(fd,LOOP_GET_STATUS64,&info))die("LOOP_GET_STATUS64");
    require(info.lo_device==(unsigned long long)bs.st_dev&&
        info.lo_inode==(unsigned long long)bs.st_ino&&
        !!(info.lo_flags&LO_FLAGS_READ_ONLY)==ro&&
        info.lo_offset==0&&info.lo_sizelimit==0,"loop identity");
    printf("EXITRD_LOOP_ATTACHED dev=%s backing=%s backing_dev=%llu inode=%llu flags=%u\n",
        dev,back,(unsigned long long)info.lo_device,(unsigned long long)info.lo_inode,info.lo_flags);
    close(b);close(fd);
    return 0;
}
int main(int argc,char **argv){
    if(argc==5&&!strcmp(argv[1],"attach"))return attach(argv[2],argv[3],argv[4]);
    if(argc==2&&!strcmp(argv[1],"pivot")){
        if(syscall(SYS_pivot_root,"/sysroot","/sysroot/.exitrd"))die("pivot_root");
        puts("EXITRD_FORWARD_PIVOT_SYSCALL");
        return 0;
    }
    fprintf(stderr,"usage: storage-tool attach /dev/loopN backing ro|rw | pivot\n");
    return 2;
}
