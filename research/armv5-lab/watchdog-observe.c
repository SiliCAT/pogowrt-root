/*
 * P03.08.04.02: read-only observation of an already-open watchdog.
 * Never open a watchdog device, change settings, or feed it.
 * Run only during stable operation; do not initiate shutdown concurrently.
 */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <linux/watchdog.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/sysmacros.h>
#include <time.h>
#include <unistd.h>

#define TARGET_FD 3
#define TARGET_PATH "/proc/1/fd/3"

static int same_object(const struct stat *a, const struct stat *b)
{
    return S_ISCHR(a->st_mode) && S_ISCHR(b->st_mode) &&
           a->st_dev == b->st_dev && a->st_ino == b->st_ino &&
           a->st_rdev == b->st_rdev;
}

static int observe(int pidfd, const struct stat *expected, int sample)
{
    struct stat before, copied, after;
    struct watchdog_info info = {0};
    struct timespec ts;
    int fd = -1, timeout = -1, left = -1, rc = -1;

    if (stat(TARGET_PATH, &before) < 0) {
        perror("stat original");
        return -1;
    }
    if (!same_object(&before, expected)) {
        fprintf(stderr, "Original FD identity changed\n");
        return -1;
    }
    fd = syscall(SYS_pidfd_getfd, pidfd, TARGET_FD, 0);
    if (fd < 0) {
        perror("pidfd_getfd");
        return -1;
    }
    if (fstat(fd, &copied) < 0 || stat(TARGET_PATH, &after) < 0) {
        perror("check copied/original FD");
        goto out;
    }
    if (!same_object(expected, &copied) || !same_object(expected, &after)) {
        fprintf(stderr, "Copied/original FD identity mismatch\n");
        goto out;
    }
    if (sample == 0) {
        if (ioctl(fd, WDIOC_GETSUPPORT, &info) < 0) {
            perror("WDIOC_GETSUPPORT");
            goto out;
        }
        if (ioctl(fd, WDIOC_GETTIMEOUT, &timeout) < 0) {
            perror("WDIOC_GETTIMEOUT");
            goto out;
        }
    }
    if (ioctl(fd, WDIOC_GETTIMELEFT, &left) < 0) {
        perror("WDIOC_GETTIMELEFT");
        goto out;
    }
    if (clock_gettime(CLOCK_MONOTONIC, &ts) < 0) {
        perror("clock_gettime");
        goto out;
    }
    rc = 0;
out:
    /* Drop our reference before printing or sleeping. */
    if (close(fd) < 0) {
        perror("close copied FD");
        rc = -1;
    }
    if (rc)
        return rc;
    if (sample == 0) {
        printf("Identity: %.32s options=0x%08x firmware=%u\n",
               info.identity, info.options, info.firmware_version);
        printf("Kernel timeout: %d seconds\n", timeout);
    }
    printf("sample=%02d monotonic=%lld.%03ld timeleft=%d\n",
           sample, (long long)ts.tv_sec, ts.tv_nsec / 1000000, left);
    return 0;
}

int main(void)
{
    struct stat original;
    char exe[128];
    ssize_t n;
    int pidfd, rc = 1;

    setvbuf(stdout, NULL, _IOLBF, 0);
    n = readlink("/proc/1/exe", exe, sizeof(exe) - 1);
    if (n < 0) {
        perror("readlink PID 1");
        return 1;
    }
    exe[n] = '\0';
    if (strcmp(exe, "/sbin/procd") != 0) {
        fprintf(stderr, "Unexpected PID 1 exe: %s\n", exe);
        return 1;
    }
    if (stat(TARGET_PATH, &original) < 0) {
        perror("stat original FD");
        return 1;
    }
    if (!S_ISCHR(original.st_mode) ||
        major(original.st_rdev) != 10 || minor(original.st_rdev) != 130) {
        fprintf(stderr, "Unexpected watchdog identity\n");
        return 1;
    }
    pidfd = syscall(SYS_pidfd_open, 1, 0);
    if (pidfd < 0) {
        perror("pidfd_open");
        return 1;
    }
    printf("Target PID=1 FD=%d rdev=%u:%u fsdev=%llu inode=%llu\n",
           TARGET_FD, major(original.st_rdev), minor(original.st_rdev),
           (unsigned long long)original.st_dev,
           (unsigned long long)original.st_ino);

    for (int i = 0; i < 16; ++i) {
        if (observe(pidfd, &original, i) < 0)
            goto out;
        if (i < 15) {
            struct timespec delay = { .tv_sec = 1, .tv_nsec = 0 };
            while (nanosleep(&delay, &delay) < 0) {
                if (errno != EINTR) {
                    perror("nanosleep");
                    goto out;
                }
            }
        }
    }
    rc = 0;
out:
    if (close(pidfd) < 0) {
        perror("close pidfd");
        rc = 1;
    }
    printf("Observer exit: rc=%d\n", rc);
    return rc;
}
