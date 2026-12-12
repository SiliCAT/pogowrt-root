#ifndef EXITRD_ACTION_H
#define EXITRD_ACTION_H
#include <signal.h>
#include <string.h>
struct exit_action {
    const char *name;
    int signo;
    const char *marker;
};
static inline const struct exit_action *parse_exit_action(int argc, char *const argv[]) {
    static const struct exit_action actions[] = {
        {"reboot", SIGTERM, "native-reboot-signal"},
        {"halt", SIGUSR1, "native-halt-signal"},
        {"poweroff", SIGUSR2, "native-poweroff-signal"}
    };
    if (argc != 2 || !argv[1]) return 0;
    for (unsigned i=0; i<sizeof(actions)/sizeof(actions[0]); i++)
        if (!strcmp(argv[1], actions[i].name)) return &actions[i];
    return 0;
}
#endif
