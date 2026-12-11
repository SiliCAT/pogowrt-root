# F02b — Runtime Bundle v1 construction evidence

2026-12-11. Source [a00b6ef](https://github.com/SiliCAT/pogowrt-root/commit/a00b6ef133676f8945bdddd60194131745aae433), run [48868645697](https://github.com/SiliCAT/pogowrt-root/actions/runs/48868645697), job150278782727. First run48868097862 stopped at version query; squashfs-tools4.6.1 unsquashfs -version without image exits1; version reporting now records independent RC, no build gate. Second run all steps completed, 5 unit tests OK.

Frozen input run48826882184 artifact16545636077, image4972544 bytes SHA256 aaa183cb110590bbaeec9d1a8288e4754c9d0a16b679f7427a084cb7a3b61629. Independent extraction A/B and construction on same host yielded archive677451 bytes, SHA256 e8191fb45cefd0caa2309e6b748d91c48908dd4fa012383c412a026582f48c0a both; Manifest SHA256 347eb1e34a6e8dc5a400b11b4ca99108708fcff5f97d2979f2dfe4358c2a633c both. [Bundle artifact16566780985](https://github.com/SiliCAT/pogowrt-root/actions/runs/48868645697/artifacts/16566780985); [evidence16566632603](https://github.com/SiliCAT/pogowrt-root/actions/runs/48868645697/artifacts/16566632603).

| Residency entity | Bytes |
|---|---:|
| /sbin/init |16549|
| /sbin/procd |83869|
| /lib/libc.so |570047|
| /lib/libgcc_s.so.1 |53250|
| /lib/libubox.so.20260213 |53309|
| /lib/libubus.so.20251202 |20566|
| /lib/libblobmsg_json.so.20260213 |8194|
| /lib/libjson_script.so.20260213 |12297|
| /usr/lib/libjson-c.so.5.4.0 |57382|
| /usr/lib/libudebug.so |8217|

Reference-only and observed-only empty. Residency883680 bytes, BusyBox430097 bytes, total regular payload1313777 bytes. 11 regular + 3 symlinks: /bin/sh -> busybox; /lib/ld-musl-arm.so.1 -> libc.so; /usr/lib/libjson-c.so.5 -> libjson-c.so.5.4.0. All source/payload observed size/hash/mode and literal link targets equal manifest. No actual ARM execution, actual merged root or runtime memory measurement; same-toolchain reproducibility only. ELF type in observation comes from manifest. F02b host construction frozen, not deployable. F02c consumes exact archive, no rebuild masquerading as same input.
