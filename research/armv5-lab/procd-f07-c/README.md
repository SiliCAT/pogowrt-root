# F07-C — R02 reliability matrix

Frozen B03 is the engineering reference; F07-B, residency and N08 files remain untouched. Each row is a new disposable QEMU disk and the exact frozen kernel/rootfs. Shared probes and T03/T05/T06/T07/T08/T09/T10 evidence retained. C helper is derived by exact, fail-on-drift source replacements from the frozen B helper; the generated C is archived. No changes to procd, kernel, production Layout, or hardware. Scenario controls are execution inputs, not report verdicts.

| Case | Variable |
|---|---|
| C01a, C01b | identical R02 reboot, independent repetition |
| C02h, C02p | native halt and poweroff via stock commands |
| C03w | managed continuous bounded-size writer, fdatasync periodically and at TERM |
| C03s | same writer, QEMU disk write throughput limited to 512 KiB/s |
| C04 | managed worker delays TERM exit 3 seconds |
| C05f | unmanaged live process holds business file FD |
| C05n | unmanaged live process holds a private mount namespace containing business mounts |
| C06m | actual MS_MOVE to deliberately missing target at /rom, after previous moves |
| C06t | intentional 18-second wait after K entry snapshot, before service deletion or mount moves |
| C07 | enumerate actual service list at K entry, extra managed service not in fixed reference names |

C05 cases are intentional negative controls for the live-task convergence gate; not pure isolation of FD vs root/cwd vs namespace kernel reference (both have a live process). No forcing termination by helper. Native final shutdown may terminate them and reboot dirty. C06m measures attempted rollback of moved mounts, not service-state restoration. C06t measures native K timeout and final behavior, not safe failure handling. Halt may leave QEMU halted until host timeout; capture kernel messages separately from QEMU process status. C03s is emulated write throttling, not real USB I/O or a physical watchdog. Each worker logs readiness, actual operations, TERM timing and sync results. Offline checks remain independent and read-only. Writer payload extraction plus SHA/size is additional evidence, not an assertion of all acknowledged records or durability under power loss. For C07 enumerate via stock ubus and jshn, prioritize known event producers present in the list, then others, bus last; extra service demonstrates scope beyond fixed names. Enumeration is one snapshot, not a guaranteed general quiescence algorithm; residual detection remains required.

Native procd owns final reboot/halt/poweroff; helper may fail without blocking final native transition. No safe failure policy assumed. 15s K runner budget is unchanged; elapsed values include instrumentation, not guarantees. Real Watchdog FD/timing, USB/MMC, actual hardware drivers and production DRBD not exercised. All findings must be audited from serial and offline evidence, not job color.
