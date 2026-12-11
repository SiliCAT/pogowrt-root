# F03b — Integrated exit regression evidence

Source ed5ff924866270cd6c6dedbbd9c06a065eec6aa8, [run48875455167](https://github.com/SiliCAT/pogowrt-root/actions/runs/48875455167). All four built and executed. B02/B03 expected host timeout, workflow reports actual failure without rewriting it.

|Case|Job|Artifact|QEMU RC|FAT fsck|EXT4 fsck|needs_recovery|
|---|---:|---:|---:|---:|---:|---|
|B01|150302829889|16568418874|0|0|0|absent|
|B02|150302830385|16570550233|124|1|0|present|
|B03|150302830389|16569469805|124|1|0|present|
|B04|150302830417|16569393172|0|0|0|absent|

B01 real 256KiB/s backend limit, 39458 completed 4096-byte writes (154.13MiB logical), TERM at115.863, fdatasync0/close0 elapsed26.948s. Residual1 until worker exit then0, all17 moves, maps/console continuous, full release, loop ENXIO twice, T08 144.779 T09 145.031, converge/commit32.232s. Offline ring4194304 bytes SHA256 857051f0cb963c7ed355d19cb1bba6b96d67a89441492badbd0b2cf82499aabe. Independently recomputed by filling blocks i%1024 with byte i%251 for i=39458-1024 through39457; matches reported extracted file hash, not direct download of bytes.

B02 MS_MOVE /rom ENOENT after /dev,/tmp,/sys,/boot moved; reverse rollback boot/sys/tmp/dev all0, mount IDs18/20/21/24/36/39/40 restored. PID1 root/cwd dev0:17 ino2; maintenance dev0:16 ino1 exe ino11, phase COMMIT_PRE_PIVOT pivoted0; heartbeat29, 97.433–237.454 (140.021s). B03 reverse pivot and continuity, remount nonexistent target ENOENT; phase RELEASE pivoted1, RAM root dev0:16 ino1, FAT18 RW ROM20 RO upper21 RW oldroot24 RW, binds25–34 retained, heartbeat27,109.434–239.472 (130.038s). Both no native reboot observed, host timeout240 RC124, FAT dirty and EXT4 journal recovery required after host stop, not a guest release result. B04 duplicate refused EEXIST17 RC1 before K, original transaction complete, converge/commit15.378s, both loops ENXIO, native reboot. All markers literal preserved and frozen SquashFS SHA aaa183cb110590bbaeec9d1a8288e4754c9d0a16b679f7427a084cb7a3b61629 unchanged. F03 normal and selected failure regressions complete, not a general crash/rollback guarantee, no stale lock takeover, no physical watchdog, no native bypass exclusion. F04 adds query-only serial maintenance, without changing frozen F03 controller.
