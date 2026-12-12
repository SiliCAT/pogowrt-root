# F05.08.04 static anchor candidate — build closeout

Source b8b2c732903801d612c1e735205937e90e8e1d5c, [run48915114126](https://github.com/SiliCAT/pogowrt-root/actions/runs/48915114126), job150440044164 success all steps. Delivery16590609912 digest sha256:9911818b4a30a18dcb291872e39f04dd92f30ce59c6e8eb85781ad8bb201b27d; evidence16590299463 digest sha256:d31f5542dd6da644e645e5fa63c5b1007c7da55d900030639ed3153474b691b3. Actual logs reviewed; archive digests from metadata, no independent ZIP download. G01 ANCHOR_TREE_GATE=PASS existing_paths=1026 hardlink_groups=0; precisely two added root:root0755 empty dirs no xattrs, root mtime recorded, native console5:1 and native anchor dirs verified. Original SHA unchanged. New aligned rootfs4972544B, filesystem4970418B, XZ block262144. G02 ANCHOR_RUNTIME_GATE=PASS manifest14 entries, source-only difference, file/alias/residency lists identical. G03 exact delivered boot/init5534B, bootstrap1924521B. Build hashes:
- rootfs 4851770a17246d2336e2e4c62de232404a0e6d8c39375041b6649fe177521f5d
- runtime 77c7a1ece2a7626b6ba68172da6db1cdc54c46603d01aff37a4f9e194a779c34
- manifest dd33c3f3b297406152d819968b6aa1700932414be968cb7cdb6efbcb30d6d32e
- init 3f8ab5a05a6e7f68762242ef805b279c5b59ddb2b5070c5b7387021c983af985
- package c58ec6c81472aef88cb879005ca8cca66cdf2679e9c458597e7f82facfc9607d

## F05.08.05 repeated clean lifecycle

Download exact new candidate, pin metadata and all four delivered file hashes; no re-render or rebuild. A built-in and B modular kernels, same candidate, fresh medium once per job, two normal admin-driven cycles each, same FAT path and bytes between cycles (compare recorded hashes). First marker written once; cycle2 reads first marker before writing separate second marker, both checked offline. Original F05 serial gates including wrapper move plus static anchor readiness and ordered marker events; normal QEMU exit. Independent offline FAT/EXT4 clean checks, no recovery, payload bytes unchanged after each cycle. Offline debugfs verifies absence of upper/.exitrd, boot, sbin/exitrd, sbin/mount_root, temporary wrapper, dev/console; no whole FAT invariance claim because business data changes. Only host harness, no guest hooks or formal code changes. Native rootfs may still write its own files; not a zero-write system. No crash/recovery or physical qualification, wrapper rollback and conflict controls separate.
