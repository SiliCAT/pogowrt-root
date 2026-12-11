# F07-D — R02 service keys, backlog, timing, shutdown authority

Frozen R02 B/C reference, fixed QEMU kernel/rootfs. Independent matrix. D derivative from exact B helper and C derivation; no changes to frozen files.

| Case | Experiment |
|---|---|
| D01 | actual ubus services f07-extra, f07_extra, f07.extra; ucode original JSON keys |
| D02a | late registration immediately after snapshot; single enumeration |
| D02b | same late registration, two enumeration rounds |
| D03a | 4MiB bounded cyclic writer, no periodic sync or write sleep, 256KiB/s write cap |
| D03b | same at 128KiB/s cap |
| D04a | wait 18s after partial mount moves, before /rom |
| D04b | wait 18s after reverse pivot, before sync and release |
| D05a | manually run original K entries except K90umount, then directly exec exit helper outside native shutdown queue; signal PID1 only after return0 |
| D05b | same controlled request with unmanaged FD-holder; blocked result issues no native request; observe degraded live guest |
| D06 | direct SIGTERM to PID1 with FD-holder, bypass controlled entry |

D01 restricted ASCII service-name grammar, not arbitrary JSON strings. D02 deterministic injection, not natural-race frequency, bounded rescan not registration freeze. D03 no guarantee of saturation or actual media durability. D04 captures native timeout with incomplete migration/release. D05 manually schedules K scripts (different from native scheduling); side effects before refusal, services not restored, eventual host timeout on refusal destructive to disposable disk, not safe guest shutdown. No native request issued by controlled caller if helper returns nonzero or exits unexpectedly. D06 shows direct signal bypass. Native procd owns final reboot, no direct reboot syscall in helper. QEMU-only guard, no watchdog changes. No physical qualification.
