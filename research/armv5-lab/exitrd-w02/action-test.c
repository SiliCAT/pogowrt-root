#include "exit-action.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    char *args[] = {"exitrd", "reboot", 0};
    const struct exit_action *a=parse_exit_action(2,args);
    assert(a && a->signo==SIGTERM && !strcmp(a->marker,"native-reboot-signal"));
    args[1]="halt";a=parse_exit_action(2,args);
    assert(a && a->signo==SIGUSR1 && !strcmp(a->marker,"native-halt-signal"));
    args[1]="poweroff";a=parse_exit_action(2,args);
    assert(a && a->signo==SIGUSR2 && !strcmp(a->marker,"native-poweroff-signal"));
    char *invalid[]={"","REBOOT","restart","--force","poweroff ","reboot;halt"};
    for(unsigned i=0;i<sizeof(invalid)/sizeof(invalid[0]);i++){
        args[1]=invalid[i];assert(!parse_exit_action(2,args));
    }
    args[1]="reboot";
    assert(!parse_exit_action(1,args)&&!parse_exit_action(3,args));
    puts("W02_ACTION_FIXTURE_OK");
    return 0;
}
