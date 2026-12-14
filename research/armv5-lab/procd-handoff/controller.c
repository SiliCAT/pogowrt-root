/* Independent static PID1 observer; not a production controller. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/reboot.h>
#include <unistd.h>
static void dump(const char *path)
{
    char buf[1024];
    ssize_t n;
    printf("PHR_POST_BEGIN %s\n", path);
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) printf("PHR_POST_UNAVAILABLE errno=%d\n", errno);
    else {
        while ((n = read(fd, buf, sizeof(buf))) > 0)
            if (write(STDOUT_FILENO, buf, n) != n) break;
        close(fd);
    }
    printf("\nPHR_POST_END %s\n", path);
}
int main(int argc, char **argv)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    printf("PHR_POST_EXEC pid=%ld argc=%d\n", (long)getpid(), argc);
    char exe[512];
    ssize_t n = readlink("/proc/1/exe", exe, sizeof(exe)-1);
    if (n >= 0) { exe[n] = 0; printf("PHR_POST_EXE=%s\n", exe); }
    n = readlink("/proc/1/ns/pid", exe, sizeof(exe)-1);
    if (n >= 0) { exe[n] = 0; printf("PHR_POST_PIDNS=%s\n", exe); }
    dump("/proc/1/stat");
    dump("/proc/1/maps");
    dump("/proc/1/status");
    dump("/proc/1/mountinfo");
    dump("/proc/sys/kernel/random/boot_id");
    const char *action = "invalid";
    if (argc == 3 && getpid() == 1) {
        char *end = NULL;
        errno = 0;
        long v = strtol(argv[2], &end, 10);
        if (!errno && *argv[2] && !*end) {
            if (v == (int)RB_AUTOBOOT) action = "reboot";
            else if (v == (int)RB_HALT_SYSTEM) action = "halt";
            else if (v == (int)RB_POWER_OFF) action = "poweroff";
        }
        printf("PHR_HANDOFF_POSITION=%s\nPHR_EVENT_RAW=%s\n", argv[1], argv[2]);
    }
    printf("PHR_MOCK_FINAL_ACTION=%s\n", action);
    for (;;) { puts("PHR_CONTROLLER_ALIVE"); sleep(5); }
}
