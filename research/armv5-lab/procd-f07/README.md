# F07 — Full-rootfs native init residency screening

First screening, not a deployable Layout. Wide observation, narrow variables, independent matrix jobs. R00–R03 share the exact PogoWrt rootfs from run 48826882184, aligned SquashFS SHA256 aaa183cb110590bbaeec9d1a8288e4754c9d0a16b679f7427a084cb7a3b61629, and the frozen ARM926 128MiB lab kernel from run 48735025004. Each job creates its own FAT/EXT4 images. The initial bootstrap uses the previously accepted official ARMv5 lab BusyBox; the live root uses the actual PogoWrt BusyBox. No host disks, network, physical watchdog or production system.

|Group|Only residency treatment|
|---|---|
|R00|native /sbin/init and /sbin/procd from business OverlayFS|
|R01|explicit RAM musl loader for init; live /sbin/procd wrapper execs RAM loader/procd, preserving arguments and environment|
|R02|bind RAM physical ELF files at native paths (init/procd + eight libraries); retain source aliases|
|R03|bind only init/procd/libc; inherited LD_LIBRARY_PATH points to RAM lib/usr/lib; test environment propagation rather than assume it|
|R04|unchanged N08 native regression using its original separate rootfs; historical reference, not single-variable comparison|

All R00–R03 use common retained tmpfs root, forward pivot, FAT + RO squash + RW ext4, native init/preinit/procd and full S/K queue, with identical laboratory-only mount_root verification shim, early observation hook, final S observation hook and K90 observation wrapper delegating to ROM umount. These common adaptations are not the frozen physical Layout; they do not alter any original firmware input. Explicit R01 changes live procd pathname semantics; R03 environment may affect children. Record effects rather than assume correctness. Existing firmware service scripts may fail on Versatile PB (Kirkwood modules, hardware, absent network, configuration). No artificial replacement of normal services, no procd source patch.

T00 offline ELF identities, interpreter, dependencies and links; T01 retained RAM mount; T02 forward pivot and file identities; T03 early native preinit PID1/FD; T04/T05 post-S service snapshot; T06 before normal reboot; T07 at original K90 entry; T10 host offline FAT/EXT4 checks and marker. T08/T09 reverse pivot/storage release deliberately not attempted in this screening. Capture unavailable observations with reasons/return codes; independent observations do not gate execution. QEMU process result is reported separately. R04 retains historical experiment assertions. Physical Orion timing is unavailable here. No claims about complete native services, reverse pivot, safe shutdown or physical storage until evidence exists.

The test root is disposable; FAT warning after stock umount is expected as a possibility, not preclassified as success/failure. Offline checks read-only; never repair the images. Fixed rootfs digest is taken from assembly job 150130427494 export report; verify downloaded file before preparing the experiment.
