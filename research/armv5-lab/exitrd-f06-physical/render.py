#!/usr/bin/env python3
"""Prepare an isolated physical-only candidate; never mutate canonical sources."""
from pathlib import Path
import shutil
import sys

src = Path(sys.argv[1])
here = Path(__file__).resolve().parent
shutil.copyfile(here / "physical-guard.h", src / "physical-guard.h")

def replace(path, old, new):
    p = src / path
    s = p.read_text()
    if s.count(old) != 1:
        raise RuntimeError(f"{path}: expected one exact source anchor")
    p.write_text(s.replace(old,new))

p=src/"request.c"
s=p.read_text()
a=s.index("static int eligible(void){")
b=s.index("static void child_error",a)
p.write_text(s[:a]+'#include "physical-guard.h"\nstatic int eligible(void){return physical_eligible();}\n'+s[b:])
replace("request.c","lab/root guard","physical-lab/root/board guard")
replace("request.c","reboot (lab only; exit all live sessions)","reboot (physical lab only; exit all live sessions)")
replace("transaction.c", "static int controlled(void){", '#include "physical-guard.h"\nstatic int controlled(void){')
replace("transaction.c", '''    /* Explicit disposable-lab opt-in, not a deployable command. */
    FILE *f=fopen("/proc/cmdline","r");char cmd[2048];
    if(!f)return 2;
    int ok=fgets(cmd,sizeof(cmd),f)!=NULL;fclose(f);
    if(!ok||!strstr(cmd,"rdinit=/init")||!strstr(cmd,"console=ttyAMA0")||!strstr(cmd,"exitrd.lab=1"))return 2;''',
'''    if(!physical_eligible()){puts("EXITRD_PHYSICAL_TRANSACTION_REFUSED");return 2;}''')
# Early boot refuses before package extraction / FAT RW; no device rediscovery.
replace("bootstrap.sh","stage=package\n",'''stage=physical-lab-admission
"$bb" awk '{
  for(i=1;i<=NF;i++){
    if($i=="pogowrt.exitrd" || $i~/^pogowrt[.]exitrd=/){
      count++;if($i!="pogowrt.exitrd=physical-lab")bad=1
    }
  }
} END{exit !(count==1&&!bad)}' /proc/cmdline
"$bb" tr '\\000' '\\n' < /sys/firmware/devicetree/base/compatible |
    "$bb" awk '$0=="cloudengines,pogoplugv4"{ok=1} END{exit !ok}'
echo EXITRD_PHYSICAL_LAB_ADMITTED
stage=package
''')
replace("build-layout.sh","F05.10 retained-FAT engineering candidate. NOT FOR PHYSICAL DEPLOYMENT.",
        "F06.02 physical-lab candidate. NOT FOR PRODUCTION. Static audit and manual deployment review required.")
replace("build-layout.sh",'''Controller and requester retain disposable QEMU lab guard. Physical sd-init, drivers,
device nodes, watchdog, arbitrary live-root admission and old-upper migration not qualified.''',
'''Physical-only boot/controller/request guard: exact pogowrt.exitrd=physical-lab and
cloudengines,pogoplugv4 DT compatible. No automatic exit. Physical watchdog and
storage lifecycle not qualified; use isolated fresh media, serial and recovery.
Do not invoke exit until live baseline is reviewed. No watchdog settings changed.''')
