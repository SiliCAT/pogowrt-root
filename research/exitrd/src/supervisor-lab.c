/* Isolated laboratory prototype, not production PID1.
 * No hardware watchdog access or reboot syscall. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define WDT_FD 3
#define PING_MS 1000
#define POLL_MS 100

static void fail(const char *msg)
{
    perror(msg);
    exit(90);
}

static void require(int ok, const char *msg)
{
    if (!ok) {
        fprintf(stderr, "ASSERTION_FAILED=%s\n", msg);
        exit(91);
    }
}

static long long now_ms(void)
{
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts) < 0)
        fail("clock_gettime");
    return (long long)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

static void sleep_ms(long ms)
{
    struct timespec ts = { ms / 1000, (ms % 1000) * 1000000 };
    while (nanosleep(&ts, &ts) < 0)
        if (errno != EINTR)
            fail("nanosleep");
}

static int fd_closed(int fd)
{
    errno = 0;
    return fcntl(fd, F_GETFD) == -1 && errno == EBADF;
}

static void assign_fd(const char *path, int target, int flags)
{
    int fd = open(path, flags, 0644);
    if (fd < 0)
        fail("open");
    if (fd != target) {
        if (dup2(fd, target) < 0)
            fail("dup2");
        if (close(fd) < 0)
            fail("close");
    }
}

static void set_cloexec(int fd, int enabled)
{
    int flags = fcntl(fd, F_GETFD);
    if (flags < 0)
        fail("F_GETFD");
    flags = enabled ? flags | FD_CLOEXEC : flags & ~FD_CLOEXEC;
    if (fcntl(fd, F_SETFD, flags) < 0)
        fail("F_SETFD");
}

static int valid_action(const char *a)
{
    return !strcmp(a, "reboot") || !strcmp(a, "halt") ||
           !strcmp(a, "poweroff");
}

static int valid_mode(const char *m)
{
    return !strcmp(m, "success") || !strcmp(m, "error") ||
           !strcmp(m, "timeout") || !strcmp(m, "signal");
}

static void launcher(const char *self, const char *mockfile,
                     const char *mode, const char *action)
{
    char ns[128];
    ssize_t n;
    struct stat st;

    printf("LAUNCHER_PID=%ld\n", (long)getpid());
    require(getpid() == 1, "launcher PID must be 1");
    n = readlink("/proc/self/ns/mnt", ns, sizeof(ns) - 1);
    if (n < 0)
        fail("readlink mount namespace");
    require((size_t)n < sizeof(ns) - 1, "mount namespace name");
    ns[n] = '\0';
    printf("LAB_MOUNT_NS=%s\n", ns);

    /* O_EXCL: never open a pre-existing path or real device. */
    assign_fd(mockfile, WDT_FD,
              O_WRONLY | O_CREAT | O_EXCL | O_APPEND | O_NOFOLLOW);
    if (fstat(WDT_FD, &st) < 0)
        fail("fstat mock");
    require(S_ISREG(st.st_mode), "mock must be a regular file");
    if (fchmod(WDT_FD, 0644) < 0)
        fail("fchmod mock");
    assign_fd("/dev/null", 4, O_RDONLY);
    assign_fd("/dev/null", 5, O_RDONLY);
    set_cloexec(WDT_FD, 1);
    set_cloexec(WDT_FD, 0);
    set_cloexec(4, 1);
    printf("FD3_HANDOFF=YES\nFD4_CLOEXEC=YES\n");

    if (close_range(5, ~0U, 0) < 0)
        fail("close_range");
    require(fd_closed(5), "FD5 explicit close");
    printf("FD5_EXPLICIT_CLOSE=YES\n");

    if (signal(SIGCHLD, SIG_IGN) == SIG_ERR)
        fail("signal");
    printf("LAUNCHER_SIGCHLD=SIG_IGN\n");
    if (setenv("WDTFD", "3", 1) < 0)
        fail("setenv");

    printf("REQUESTED_ACTION=%s\nEXEC_SUPERVISOR=YES\n", action);
    fflush(NULL);
    execl(self, self, "supervisor", mode, action, (char *)NULL);
    fail("exec supervisor");
}

static void worker(const char *mode)
{
    if (close(WDT_FD) < 0)
        fail("worker close watchdog");
    require(fd_closed(WDT_FD), "worker inherited watchdog FD");
    printf("WORKER_PID=%ld\nWORKER_WDTFD_CLOSED=YES\nWORKER_MODE=%s\n",
           (long)getpid(), mode);
    if (!strcmp(mode, "timeout")) {
        printf("WORKER_BLOCKED=YES\n");
        for (;;)
            pause();
    }
    sleep_ms(2400);
    if (!strcmp(mode, "error"))
        _exit(7);
    if (!strcmp(mode, "signal")) {
        raise(SIGKILL);
        _exit(99);
    }
    _exit(0);
}

static int supervisor(const char *mode, const char *action)
{
    struct stat st;
    struct sigaction sa;
    sigset_t mask;
    const char *wdt_env = getenv("WDTFD");
    int status = 0, timed_out = 0, ping_count = 0;
    long long start, deadline, last_ping = -1, max_gap = 0;
    long long kill_deadline = 0;
    pid_t child;

    printf("SUPERVISOR_PID=%ld\n", (long)getpid());
    require(getpid() == 1, "supervisor PID must be 1");
    require(wdt_env && !strcmp(wdt_env, "3"), "WDTFD environment");
    if (fstat(WDT_FD, &st) < 0)
        fail("fstat watchdog");
    require(S_ISREG(st.st_mode), "mock watchdog must be regular file");
    require(fcntl(WDT_FD, F_GETFD) == 0, "watchdog FD handoff");
    require(fd_closed(4), "FD4 CLOEXEC");
    require(fd_closed(5), "FD5 explicit close");
    printf("WDTFD_INHERITED=YES\nMOCK_WATCHDOG_REGULAR_FILE=YES\n"
           "FD4_CLOSED_AFTER_EXEC=YES\nFD5_CLOSED_AFTER_EXEC=YES\n");
    unsetenv("WDTFD");

    if (sigaction(SIGCHLD, NULL, &sa) < 0)
        fail("sigaction get");
    require(sa.sa_handler == SIG_IGN, "expected inherited SIGCHLD ignore");
    printf("SIGCHLD_IGNORE_INHERITED=YES\n");
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = SIG_DFL;
    sigemptyset(&sa.sa_mask);
    if (sigaction(SIGCHLD, &sa, NULL) < 0)
        fail("sigaction restore");
    sigemptyset(&mask);
    if (sigprocmask(SIG_SETMASK, &mask, NULL) < 0)
        fail("sigprocmask");
    printf("SIGCHLD_RESTORED=YES\nSUPERVISOR_ACTION=%s\n", action);

    start = now_ms();
    deadline = start + (!strcmp(mode, "timeout") ? 3500 : 8000);
    child = fork();
    if (child < 0)
        fail("fork");
    if (child == 0) {
        worker(mode);
        _exit(99);
    }
    for (;;) {
        long long now = now_ms();
        pid_t result;
        if (last_ping < 0 || now - last_ping >= PING_MS) {
            if (last_ping >= 0 && now - last_ping > max_gap)
                max_gap = now - last_ping;
            if (dprintf(WDT_FD, "%lld\n", now - start) < 0)
                fail("mock watchdog ping");
            printf("WDT_PING=%d ELAPSED_MS=%lld\n", ++ping_count, now - start);
            last_ping = now;
        }
        result = waitpid(child, &status, WNOHANG);
        if (result == child)
            break;
        if (result < 0) {
            if (errno == EINTR)
                continue;
            fail("waitpid");
        }
        if (!timed_out && now >= deadline) {
            timed_out = 1;
            printf("WORKER_TIMEOUT=YES\n");
            if (kill(child, SIGKILL) < 0 && errno != ESRCH)
                fail("kill worker");
            kill_deadline = now + 3000;
        }
        if (timed_out && now >= kill_deadline) {
            fprintf(stderr, "WORKER_REAP_TIMEOUT\n");
            return 92;
        }
        sleep_ms(POLL_MS);
    }
    printf("WORKER_REAPED=YES\nWDT_PING_COUNT=%d\nWDT_MAX_GAP_MS=%lld\n",
           ping_count, max_gap);
    if (WIFEXITED(status))
        printf("WORKER_EXIT_RC=%d\n", WEXITSTATUS(status));
    if (WIFSIGNALED(status))
        printf("WORKER_SIGNAL=%d\n", WTERMSIG(status));
    require(ping_count >= 3, "keepalive count");
    require(max_gap <= 2000, "keepalive interval");

    if (timed_out) {
        printf("RESULT=TIMEOUT\nMOCK_FINAL_ACTION=NONE\n");
        return 21;
    }
    if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
        printf("RESULT=WORKER_FAILED\nMOCK_FINAL_ACTION=NONE\n");
        return 20;
    }
    printf("RESULT=SUCCESS\nMOCK_FINAL_ACTION=%s\n", action);
    return 0;
}

int main(int argc, char **argv)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    if (argc == 5 && !strcmp(argv[1], "launch")) {
        require(valid_mode(argv[3]), "mode");
        require(valid_action(argv[4]), "action");
        launcher(argv[0], argv[2], argv[3], argv[4]);
    }
    if (argc == 4 && !strcmp(argv[1], "supervisor")) {
        require(valid_mode(argv[2]), "mode");
        require(valid_action(argv[3]), "action");
        return supervisor(argv[2], argv[3]);
    }
    return 99;
}
