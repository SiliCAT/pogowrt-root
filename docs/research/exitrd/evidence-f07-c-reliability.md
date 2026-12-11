# F07-C — R02 reliability evidence

2026-12-11; source 9c5db2b395faca69b7ec1afd5334790a8cefbe07; [run 48857081678](https://github.com/SiliCAT/pogowrt-root/actions/runs/48857081678). Same frozen ARM926 128MiB QEMU kernel and PogoWrt RootFS as F07-B. Not physical qualification.

|Case|Job|Artifact|Guest K helper s|QEMU RC|FAT fsck RC|EXT4 fsck RC|needs_recovery|
|---|---:|---:|---:|---:|---:|---:|---|
|C01a|150237649544|16561421374|9.407|0|0|0|absent|
|C01b|150237649535|16562555503|7.998|0|0|0|absent|
|C02h|150237649534|16561406648|7.894|124|0|0|absent|
|C02p|150237649888|16560677080|8.507|124|0|0|absent|
|C03w|150237649548|16561581566|8.114|0|0|0|absent|
|C03s|150237649799|16561491313|8.135|0|0|0|absent|
|C04|150237649852|16562360940|8.188|0|0|0|absent|
|C05f|150237649554|16561292008|n/a|0|1|0|present|
|C05n|150237649645|16560966968|n/a|0|1|0|present|
|C06m|150237649605|16562390723|n/a|0|1|0|present|
|C06t|150237649049|16560957164|n/a|0|1|0|present|
|C07|150237649664|16560996835|n/a|0|1|0|present|

All 12 marker present, SquashFS unchanged, EXT4 state clean even with needs_recovery. First seven: reverse pivot, file maps/console continuous, old root normal umount, both loop ENXIO, FAT RO and unmounted before final native action. C02h System halted; C02p Power off not available: System halted instead; host timeout after halt, not a storage release error. No physical poweroff proof.

C03w: 367 completed 4KiB writes, 1503232 bytes; 22 periodic fdatasync, mean37.0ms max63ms; final sync61ms RC0 close0; offline SHA b868e9011893e181b5c0ede49ad792cc2e8f6143bcc975ff0a997efb424ce258. C03s bps_wr524288: 320 writes, 1310720 bytes, 20 periodic sync mean90.4ms max150ms, final2ms RC0 close0; SHA d432c8cf3fba102e0b34c7748d691f05942604f1bbfd1b0841d0a73b434693d5. Pattern block i filled with i%251; both below 512-block wrap. Nominal 200KiB/s before sync, not sustained saturation at 512KiB/s. C04 TERM delay3.009s.

C05f PID1835 FD3 /f07-marker and root/cwd business root; C05n PID1835 mount ns4026532109 with root/cwd business root; both blocked remaining userspace and /dev rollback RC0, native reboot nonetheless. Live-task controls, not isolated FD vs namespace. C06m /rom target errno2; rollback /boot,/sys,/tmp,/dev all RC0, root/cwd dev0:17 ino2, mountinfo restored, services not restored, native reboot. C06t 18s sleep after snapshot, no return marker, reboot after approx16.47s external serial interval; cancel callback not directly traced. C06t e2fsck -n skipped journal replay, reported free blocks/inodes mismatch despite RC0.

C07 raw ubus name f07-extra, jshn key f07_extra, delete RC4, residual worker, blocked then reboot. jshn shell identifier normalization; reverse substitution ambiguous. Next use original JSON keys via existing ucode; verify collision live. Abnormal cases show K helper is not shutdown authority. Native procd may reboot after nonzero return or timeout.

D distinguishes cooperative pre-request control from universal enforcement. Original procd signal.c handles SIGTERM/SIGINT reboot, SIGUSR1 halt, SIGUSR2/SIGPWR poweroff; system.c system.reboot invokes procd_shutdown; state.c/inittab.c/rcS.c do not make K status a veto. Crash path and privileged direct reboot remain outside cooperative gate. No procd/kernel patch admitted. Failure injection only in disposable guest.
