# F04 — Interactive RAM maintenance evidence

Source 206d014a05f85af0883cc6f5cd97ba136863ff00, [run48878713049](https://github.com/SiliCAT/pogowrt-root/actions/runs/48878713049). Three independent cases compiled and executed.

|Case|Job|Artifact|Harness RC|FAT fsck|EXT4 fsck|needs_recovery|
|---|---:|---:|---:|---:|---:|---|
|M00|150314236340|16570013282|0|0|0|absent|
|M01|150314236959|16572175630|124|1|0|present|
|M02|150314237056|16570924593|124|1|0|present|

M00 full normal release, reverse pivot, PID1 maps/console continuous, both loops detach poll1 and ENXIO again, native reboot, converge/commit13.795s vs F03a13.592s (not strict performance comparison). No maintenance entered. M01 actual MS_MOVE /rom ENOENT, four rollback moves0, chroot0; phase COMMIT_PRE_PIVOT, reason=mount move, errno=-1 (actual errno2 preserved in operation log; not carried into summary), pivoted0, owner1521. Record fprintf48 close0. M02 real postpivot remount ENOENT, phase RELEASE, reason=/exitrd/nonexistent-mount errno2 pivoted1 owner1521, record62 close0. Both actual serial queries: help/status/mounts/loops/processes/pid1/memory all completed, request-reboot and status;help unknown, 80 chars invalid, final status unchanged; 11/11 host inputs with guest responses. M01 heartbeat39,104.809–295.367 (190.558s), M02 heartbeat38,110.831–296.361 (185.530s). No native reboot observed. Host 300s timeout, driver RC124 while QEMU SIGTERM handler return0. Offline dirty/recovery after host stop is not guest shutdown.

M01 self mountinfo4 entries (RAM and early dev/proc/sys), PID1 view24 entries including FAT18/boot ROM20/rom upper21/overlay L24/; PID1 root/cwd0:17 ino2; M02 both views24 entries, FAT18 /storage/boot, ROM20 /storage/rom, upper21 /storage/upper, L24 /sysroot, PID1 root/cwd0:16 ino1. Both PID1 exe dev0:16 ino38 (M02 /kept-elf/07), only procd and helper in userspace scan (residual0 excludes both); no askfirst observed in these scans, no exclusivity proof. Loop sysfs 7:0 RO1,7:1 RO0 offset0 sizelimit0, paths follow actual moves; no mutation. MemTotal121832KiB, MemAvailable72648/73008, Shmem3504 both; whole-system observation, not isolated maintenance cost. All offline markers preserved and frozen squash SHA aaa183cb110590bbaeec9d1a8288e4754c9d0a16b679f7427a084cb7a3b61629 unchanged. F04 query-only maintenance qualification in QEMU complete; physical serial/Watchdog, arbitrary crash, recovery and native bypass still open. F05 canonical source directly includes verified maintenance behavior; historic F03 files retained as frozen regression inputs.
