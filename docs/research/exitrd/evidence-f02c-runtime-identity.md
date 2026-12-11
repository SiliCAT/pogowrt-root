# F02c.01–02 — ARM runtime identity evidence

2026-12-11. Source [60a03d6](https://github.com/SiliCAT/pogowrt-root/commit/60a03d6711913c2d060b32ae50a4f17d2576eefb), [run48870446810](https://github.com/SiliCAT/pogowrt-root/actions/runs/48870446810), frozen kernel/rootfs and exact F02b runtime artifact. All seven jobs completed. Each extracted exact archive into tmpfs, verified regular-file hashes, executed chroot /bin/sh (armv5tejl), Loader --list BusyBox/init/procd RC0. No native init/procd startup. BusyBox --list RC127, "-list: applet not found", all seven; direct applets used by harness worked. Do not treat failed enumeration as missing entire runtime; direct capability observations still needed. C00 post-extraction MemTotal121832kB, MemAvailable110176kB, Shmem3872kB; bootstrap and extracted copy both present, not isolated footprint.

|Case|Job|Artifact|Final differences|Verifier RC|Observation|
|---|---:|---:|---:|---:|---|
|C00|150285171913|16565893933|0|0|unchanged|
|C01|150285171948|16567562664|1|1|procd size83869 unchanged, bytes_equal0|
|C02|150285171852|16566338136|1|1|libjson-c alias target changed|
|C03|150285171406|16568020608|1|1|higher-priority /lib/libjson-c.so.5 present, size57382|
|C04|150285171686|16566909919|1|1|unexpected loader config present|
|C05|150285171728|16566238078|3|1|directory symlink plus two candidate paths parent_errno20|
|C06|150285171934|16568130374|1|1|libudebug mode changed|

All RAM reference and initial Live Root scans 22 rows, zero differences/errors. All final scans22 rows, zero plan errors. Six mutations separately detected without report-driven flow control. All normal test-harness storage release, loops detached poll1, QEMU0, FAT/EXT4 fsck0, EXT4 needs_recovery absent. RootFS SHA aaa183cb110590bbaeec9d1a8288e4754c9d0a16b679f7427a084cb7a3b61629 and runtime SHA e8191fb45cefd0caa2309e6b748d91c48908dd4fa012383c412a026582f48c0a unchanged. C05 three observations are correlated, not three independent failures. No concurrent mutation, actual loader execution under mutated root, or formal boot admission policy tested. F02c.03 isolates actual FAT script and Management Root switch_root; F02c.04 native forward pivot and explicit admission policy remain distinct.
