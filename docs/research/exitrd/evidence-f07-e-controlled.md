# F07-E — Controlled transaction evidence

2026-12-11. Source [2d7e4e6](https://github.com/SiliCAT/pogowrt-root/commit/2d7e4e62d9c854677a7d6741a48b89756b2d4975), [run 48863047615](https://github.com/SiliCAT/pogowrt-root/actions/runs/48863047615). Frozen R02, ARM926 128MiB, kernel run48735025004, PogoWrt rootfs run48826882184. No physical Watchdog qualification.

| Case | Job | Artifact | Helper s | QEMU RC | FAT fsck RC | EXT4 needs_recovery |
|---|---:|---:|---:|---:|---:|---|
|E01a|150258856779|16564671443|31.176|0|0|absent|
|E01b|150258856794|16563736960|33.788|0|0|absent|
|E02a|150258856983|16564731515|n/a|124|1|present|
|E02b|150258856784|16563042933|n/a|124|1|present|
|E03|150258856122|16563806639|15.162|0|0|absent|
|E04|150258856947|16562828575|n/a|124|1|present|
|E05|150258856898|16564226317|8.552|0|0|absent|
|E06|150258856920|16563267222|n/a|0|1|present|

All eight EXT4 fsck RC0, marker present, SquashFS SHA256 aaa183cb110590bbaeec9d1a8288e4754c9d0a16b679f7427a084cb7a3b61629. Four completed controlled transactions: reverse pivot, map/console continuity, normal oldroot release, both loops ENXIO, FAT RO/normal unmount, helper RC0 then native reboot. Helper timing excludes manual K scripts and final native shutdown. E01a 45139 completed 4KiB writes, final fdatasync27.457s RC0 close0, 4194304-byte offline payload SHA256 cea8e443a22a77b90619bc57ea1229e4a1e27ccb269c4381e5350b3bf56f3396 independently reproduced from cyclic write algorithm; logical writes176.32MiB, not physical throughput. D03a different actual write count, no strict performance comparison. E01b worker delay30.003s. E03 four scans14/4/3/3 services; sysntpd/urngd persisted in listing despite delete RC0, reason unknown; late service deleted, ubus last, actual residual tasks reached0. E05 lock acquired, second request errno17 RC1 before K scripts, original completed.

E02a ENOENT /rom move, four reverse-order mount rollbacks RC0; E02b reverse pivot then ENOENT remount target, no rollback; E04 180s residual user task budget, /dev rollback RC0. All three no native request, maintenance chroot RC0, helper exe dev0:16 ino6, root/cwd dev0:16 ino1. E02a alive31 records 150.035s, E02b 27 records130.031s, E04 40 records195.046s (first-last guest monotonic); host timeout not guest reboot, dirty offline state not evidence of guest-initiated unsafe shutdown. E02b retained /sysroot overlay RW, /storage/boot FAT RW, /storage/rom squashfs RO, /storage/upper EXT4 RW. No full business restoration, interactive maintenance or transaction resume. atexit only catches ordinary exits, not SIGKILL/panic. Lock ownership death and post-pivot duplicates not tested. E06 ubus system reboot RC0, native K cancellation before convergence, reboot dirty; independent bypass of L2. No global guarantee.

Decision: freeze broad QEMU mechanism studies N08/F07-A–E. R02 + controlled D05/E path is experimental engineering baseline. Normal path and conditional refusal are supported, not universal fail-closed shutdown. Physical watchdog continuity, actual USB/MMC, upgrade and DRBD service-specific dependencies remain open. See [engineering contract](controlled-architecture-v0.2.md).
