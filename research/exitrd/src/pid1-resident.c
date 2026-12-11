/* P03.01-05: static RAM PID1, child pivots, no reboot or real watchdog. */
#define _GNU_SOURCE
#include <errno.h>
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
int main(int argc, char **argv)
{
    int p[2], q[2], fd = -1, status, neg;
    pid_t child;
    struct stat old, ram, exe;
    setvbuf(stdout, NULL, _IONBF, 0);
    need(argc == 2 && (!strcmp(argv[1],"positive") || !strcmp(argv[1],"old-fd")), "mode");
    neg = !strcmp(argv[1],"old-fd");
    need(getpid() == 1, "isolated PID1 only");
    need(close_range(3, ~0U, 0) == 0, "close inherited FDs");
    need(chdir("/") == 0, "initial cwd");
    old = identify("/");
    ram = identify("/exitrd");
    exe = identify("/exitrd/bin/resident");
    need(old.st_dev != ram.st_dev, "distinct root");
    need(same(exe, identify("/exitrd/proc/1/exe")), "RAM executable identity");
    printf("P03_MODE=%s\nPID1_BEFORE=%ld\n", argv[1], (long)getpid());
    inspect_link("/exitrd/proc/1/exe");
    inspect_link("/exitrd/proc/1/root");
    inspect_link("/exitrd/proc/1/cwd");
    show("/exitrd/proc/1/maps");
    if (neg) {
        fd = open("/marker", O_RDONLY);
        need(fd >= 0, "open negative old-root FD");
        printf("OLDROOT_FD_HELD=%d\n", fd);
    }
    need(pipe(p) == 0 && pipe(q) == 0, "pipes");
    child = fork();
    need(child >= 0, "fork");
    if (child == 0) {
        close(p[0]); close(q[1]);
        if (neg) close(fd); /* Only PID1 keeps the deliberately busy file. */
        need(getpid() != 1, "worker must not be PID1");
        printf("PIVOT_CALLER_PID=%ld\n", (long)getpid());
        need(syscall(SYS_pivot_root, "/exitrd", "/exitrd/oldroot") == 0, "child pivot_root");
        need(chdir("/") == 0, "worker cwd");
        printf("WORKER_PIVOT_ROOT=YES\n");
        send_byte(p[1]); recv_byte(q[0]);
        if (neg) {
            errno = 0;
            int rc = umount2("/oldroot", 0);
            int e = errno;
            printf("HELD_FD_UMOUNT_RC=%d ERRNO=%d\n", rc, e);
            need(rc == -1 && e == EBUSY, "negative control EBUSY");
            send_byte(p[1]); recv_byte(q[0]);
        }
        need(umount2("/oldroot", 0) == 0, "ordinary oldroot umount");
        printf("OLDROOT_UNMOUNTED=YES\n");
        send_byte(p[1]); close(p[1]); close(q[0]);
        _exit(0);
    }
    close(p[1]); close(q[0]);
    recv_byte(p[0]);
    need(same(ram, identify("/")) && same(ram, identify(".")), "PID1 root and cwd updated");
    need(same(ram, identify("/proc/1/root")) && same(ram, identify("/proc/1/cwd")), "proc root cwd");
    need(same(old, identify("/oldroot")), "old root identity");
    need(same(exe, identify("/proc/1/exe")), "same RAM executable");
    printf("PID1_ROOT_CWD_UPDATED=YES\nPID1_RAM_EXE_SAME=YES\n");
    inspect_link("/proc/1/exe"); inspect_link("/proc/1/root"); inspect_link("/proc/1/cwd");
    show("/proc/1/maps");
    show("/proc/1/mountinfo");
    for (int i=0;i<32;i++) {
        char path[64];
        if (fcntl(i, F_GETFD) < 0) continue;
        snprintf(path, sizeof(path), "/proc/1/fd/%d", i);
        inspect_link(path);
    }
    send_byte(q[1]);
    if (neg) {
        recv_byte(p[0]);
        need(close(fd) == 0, "close old-root FD");
        printf("PID1_OLDROOT_FD_CLOSED=YES\n");
        send_byte(q[1]);
    }
    recv_byte(p[0]);
    close(p[0]); close(q[1]);
    need(waitpid(child, &status, 0) == child && WIFEXITED(status) && WEXITSTATUS(status)==0, "worker exit");
    need(same(ram, identify("/")) && same(exe, identify("/proc/1/exe")), "PID1 still resident");
    need(!same(old, identify("/oldroot")), "old mount no longer present");
    printf("PID1_AFTER=%ld\nPID1_UNCHANGED=YES\nPID1_REEXECUTED=NO\n", (long)getpid());
    show("/proc/1/mountinfo");
    printf("P03_CASE_COMPLETE=YES\n");
    return 0;
}
