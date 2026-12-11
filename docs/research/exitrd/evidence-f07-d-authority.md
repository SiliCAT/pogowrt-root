# F07-D — shutdown authority and slow I/O evidence

2026-12-11. Source 34e1aed2931989009243b091c7490a9aaac901b8; [run 48860627999](https://github.com/SiliCAT/pogowrt-root/actions/runs/48860627999). First run 48859960865: all ten compiled and packed, stopped on stale checksum report filename, no guest execution. Same frozen R02 kernel/rootfs and ARM926/128MiB environment.

|Case|Job|Artifact|QEMU RC|FAT fsck RC|EXT4 needs_recovery|Observation|
|---|---:|---:|---:|---:|---|---|
|D01|150250269880|16561874041|0|0|absent|14 names, three collision names separately deleted RC0; helper10.243s|
|D02a|150250269736|16563340156|0|1|present|single snapshot missed late service; blocked then reboot|
|D02b|150250269759|16563500291|0|0|absent|second snapshot four names including late; delete RC0; helper10.274s|
|D03a|150250269362|16563665939|0|1|present|final fdatasync29.969s RC0, helper blocked, reboot|
|D03b|150250269734|16561959100|0|1|present|SCSI panic before T07, no marker or writer extraction|
|D04a|150250269683|16560779471|0|1|present|timeout after dev,tmp,sys,boot moves, before rom|
|D04b|150250269708|16563065524|0|1|present|timeout after pivot and map continuity, before sync|
|D05a|150250269632|16563121338|0|0|absent|controlled release then PID1 signal; helper8.861s|
|D05b|150250269640|16562807230|124|1|present|blocked; no native request; five alive records, host timeout|
|D06|150250269694|16563046360|0|1|present|direct PID1 SIGTERM bypass; blocked, rollback dev then reboot|

All EXT4 fsck RC0 including journal-recovery cases, so not sufficient. SquashFS hash unchanged. D03b debugfs marker/dump RC0 despite file-not-found; no conclusion about journal-replayed data. All others marker present. D03a 251801 completed 4KiB cyclic writes (983.60MiB logical), file4194304 bytes, final sync RC0 close0, offline SHA256 4b79ee46a1a87cff17b5b957ce3d311458592af0260e288affda2370490618e4. No completed rollback marker after blocked. D03b QEMU SCSI tag375 abort then sym53c8xx_2/sym_hipd.c:3387 assertion panic, last progress411648; not ExitRD algorithm evidence. D04a/b 18s injected sleeps did not return; approx10s external serial interval to reboot, no direct runqueue callback trace.

D01 ucode retains f07-extra/f07_extra/f07.extra independently (restricted ASCII grammar). D02b second snapshot f07-late/sysntpd/ubus/urngd; bounded rescans not registration freeze. D05a six manually invoked K scripts RC0, then controlled helper reverse pivot, oldroot normal release, both loop ENXIO, FAT RO/umount, RC0 then SIGTERM to PID1 RC0 and native reboot. D05b same K sequence, residual FD worker, /dev rollback RC0, controlled RC1, no native request, five alive marks over10s and host timeout about114s later. Not a recovered business system; host stop is external abrupt termination, no proof of clean shutdown. D06 establishes bypass counterexample. L1 mechanism and L2 cooperative controlled gate validated in QEMU, L3 universal shutdown enforcement not established. No kernel/procd patch. D05 still uses 6/8/10/11s experimental internal budgets, fixed services and no long-lived maintenance owner; E addresses those boundaries. Physical Watchdog25s/5s observations remain separate; no real hardware proof.
