#!/usr/bin/env python3
import difflib
import pathlib
import sys
old = pathlib.Path(sys.argv[1]).read_text()
new = old
def replace_once(anchor, replacement):
    global new
    if new.count(anchor) != 1:
        raise SystemExit(f"unexpected source anchor: {anchor!r}")
    new = new.replace(anchor, replacement, 1)
replace_once("#include <fcntl.h>\n", "#include <fcntl.h>\n#include <errno.h>\n#include <string.h>\n")
hook = r'''
/* PHR laboratory only. No watchdog or real final action in this increment. */
static void phr_dump(const char *path)
{
	char buf[1024];
	ssize_t n;
	int fd = open(path, O_RDONLY | O_CLOEXEC);
	fprintf(stderr, "PHR_PRE_BEGIN %s\n", path);
	if (fd >= 0) {
		while ((n = read(fd, buf, sizeof(buf))) > 0)
			if (write(STDERR_FILENO, buf, n) != n)
				break;
		close(fd);
	} else {
		fprintf(stderr, "PHR_PRE_UNAVAILABLE errno=%d\n", errno);
	}
	fprintf(stderr, "\nPHR_PRE_END %s\n", path);
}

static void phr_handoff(const char *position)
{
	char lab[16], mode[16], event[32], exe[256];
	char *l = get_cmdline_val("phr.lab", lab, sizeof(lab));
	char *m = get_cmdline_val("phr.handoff", mode, sizeof(mode));
	if (!l || strcmp(l, "1") || !m || strcmp(m, position))
		return;
	fprintf(stderr, "PHR_PRE_EXEC position=%s pid=%ld event=%d\n",
		position, (long)getpid(), reboot_event);
	if (watchdog_fd() != NULL) {
		fprintf(stderr, "PHR_BLOCKED unexpected watchdog fd\n");
		goto hold;
	}
	ssize_t len = readlink("/proc/1/exe", exe, sizeof(exe)-1);
	if (len >= 0) {
		exe[len] = 0;
		fprintf(stderr, "PHR_PRE_EXE=%s\n", exe);
	}
	len = readlink("/proc/1/ns/pid", exe, sizeof(exe)-1);
	if (len >= 0) {
		exe[len] = 0;
		fprintf(stderr, "PHR_PRE_PIDNS=%s\n", exe);
	}
	phr_dump("/proc/1/stat");
	phr_dump("/proc/1/maps");
	phr_dump("/proc/1/status");
	phr_dump("/proc/sys/kernel/random/boot_id");
	snprintf(event, sizeof(event), "%d", reboot_event);
	char *argv[] = { "/.management/handoff-controller", (char *)position, event, NULL };
	execv(argv[0], argv);
	fprintf(stderr, "PHR_EXEC_ERROR errno=%d\n", errno);
hold:
	while (1)
		sleep(1);
}

'''
replace_once("static void state_enter(void)\n", hook + "static void state_enter(void)\n")
replace_once("\tcase STATE_HALT:\n", "\tcase STATE_HALT:\n\t\tphr_handoff(\"early\");\n")
replace_once("\t\tperform_halt();\n", "\t\tphr_handoff(\"late\");\n\t\tperform_halt();\n")
sys.stdout.writelines(difflib.unified_diff(old.splitlines(True), new.splitlines(True),
                                          fromfile="a/state.c", tofile="b/state.c"))
