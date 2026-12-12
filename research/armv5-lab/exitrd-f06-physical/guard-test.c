#define _GNU_SOURCE
#define EXITRD_GUARD_FIXTURE
#include "physical-guard.h"
#include <assert.h>
int main(void){
    char yes[]="console=ttyS0,115200 pogowrt.exitrd=physical-lab pogowrt.boot=usb";
    char no[]="rdinit=/init console=ttyAMA0 exitrd.lab=1";
    char suffix[]="pogowrt.exitrd=physical-lab-extra";
    char duplicate[]="pogowrt.exitrd=physical-lab pogowrt.exitrd=physical-lab";
    char conflict[]="pogowrt.exitrd=physical-lab pogowrt.exitrd=none";
    char prefix[]="x_pogowrt.exitrd=physical-lab";
    char bare[]="pogowrt.exitrd pogowrt.exitrd=physical-lab";
    assert(physical_tokens(yes));
    assert(!physical_tokens(no)&&!physical_tokens(suffix)&&!physical_tokens(duplicate));
    assert(!physical_tokens(conflict)&&!physical_tokens(prefix)&&!physical_tokens(bare));
    const char board[]="cloudengines,pogoplugv4\0marvell,kirkwood-88f6192\0marvell,kirkwood";
    const char other[]="cloudengines,pogoplugv4-other\0marvell,kirkwood";
    assert(physical_board(board,sizeof(board)));
    assert(!physical_board(other,sizeof(other)));
    assert(!physical_board(board,sizeof(board)-1));
    puts("F06 guard fixture: exact token and compatible cases exercised");
    return 0;
}
