#define _GNU_SOURCE
#include <sched.h>
#include <sys/mount.h>
#include <unistd.h>
#include <stdio.h>
int main(void) {
    if(unshare(CLONE_NEWNS)<0){perror("W02 unshare");return 2;}
    if(mount(NULL,"/",NULL,MS_REC|MS_PRIVATE,NULL)<0){perror("W02 private mount");return 2;}
    puts("W02_PRIVATE_NAMESPACE_READY");
    fflush(stdout);
    execl("/bin/sh","sh","/.exitrd/storage/boot/w02-entry.sh",(char *)0);
    perror("W02 exec probe");return 2;
}
