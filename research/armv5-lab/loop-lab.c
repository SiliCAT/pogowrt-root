/* Dedicated QEMU guest test helper; only fixed guest loop0/1 allowed. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <linux/loop.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <unistd.h>

static void fail(const char *msg) { perror(msg); exit(1); }
static void need(int ok, const char *msg) {
    if (!ok) { fprintf(stderr, "loop-lab: %s\n", msg); exit(1); }
}
static int open_loop(const char *name, int writable) {
    need(!strcmp(name, "/dev/loop0") || !strcmp(name, "/dev/loop1"), "unexpected loop");
    int fd = open(name, (writable ? O_RDWR : O_RDONLY) | O_CLOEXEC);
    if (fd < 0) fail(name);
    return fd;
}
static void identity(int fd, const char *path, int ro) {
    struct loop_info64 info;
    struct stat st;
    if (stat(path, &st) || ioctl(fd, LOOP_GET_STATUS64, &info)) fail("identity");
    need(info.lo_device == (unsigned long long)st.st_dev &&
         info.lo_inode == (unsigned long long)st.st_ino, "backing identity mismatch");
    need(!!(info.lo_flags & LO_FLAGS_READ_ONLY) == ro, "loop RO mismatch");
    printf("LOOP_IDENTITY=%s inode=%llu flags=%u\n", path,
           (unsigned long long)info.lo_inode, info.lo_flags);
}
int main(int argc, char **argv) {
    need(argc == 5, "usage: loop-lab attach|detach /dev/loopN backing ro|rw");
    need(!strcmp(argv[4], "ro") || !strcmp(argv[4], "rw"), "mode");
    int ro = !strcmp(argv[4], "ro");
    int fd = open_loop(argv[2], !strcmp(argv[1], "attach"));
    if (!strcmp(argv[1], "attach")) {
        struct loop_info64 info = {0};
        errno = 0;
        need(ioctl(fd, LOOP_GET_STATUS64, &info) < 0 && errno == ENXIO, "loop already bound");
        int back = open(argv[3], (ro ? O_RDONLY : O_RDWR) | O_CLOEXEC);
        if (back < 0) fail("backing open");
        struct loop_config cfg = {0};
        cfg.fd = (unsigned int)back;
        cfg.info.lo_flags = ro ? LO_FLAGS_READ_ONLY : 0;
        snprintf((char *)cfg.info.lo_file_name, LO_NAME_SIZE, "%s", argv[3]);
        if (ioctl(fd, LOOP_CONFIGURE, &cfg)) fail("LOOP_CONFIGURE");
        close(back);
        identity(fd, argv[3], ro);
        close(fd);
        printf("LOOP_ATTACHED=%s\n", argv[2]);
        return 0;
    }
    need(!strcmp(argv[1], "detach"), "action");
    identity(fd, argv[3], ro);
    if (ioctl(fd, LOOP_CLR_FD, 0)) fail("LOOP_CLR_FD");
    close(fd);
    for (int i = 1; i <= 50; ++i) {
        struct loop_info64 info;
        fd = open_loop(argv[2], 0);
        int rc = ioctl(fd, LOOP_GET_STATUS64, &info), e = errno;
        close(fd);
        if (rc < 0 && e == ENXIO) {
            printf("LOOP_DETACHED=%s poll=%d\n", argv[2], i);
            return 0;
        }
        need(rc == 0, "unexpected LOOP_GET_STATUS64 error");
        usleep(100000);
    }
    need(0, "loop not detached within 5s");
    return 1;
}
