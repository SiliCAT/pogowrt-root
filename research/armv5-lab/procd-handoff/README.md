# PHR — PID1 Shutdown Handoff Research

Research branch only. PHR00–02 / PHR10 plus two PHR20 reboot-event
smoke cases. No physical devices, persistent disks, R02 binds or BusyBox-M
build. Management root is a distinct tmpfs containing a static observer,
not a production controller. Live Root is another tmpfs. Direct native
procd startup uses controlled inittab/S/K/ubus, not full init/preinit.

The release SDK base feed must be pinned; verify procd recipe source
revision and mirror hash, record actual feed HEAD and SDK configuration.
P0 official binary, P1 unmodified rebuilt binary, P2 same recipe with
reviewable generated patch. The research SDK build uses CONFIG_AUTOREMOVE=
for both P1 and P2 to retain the prepared source and stripped APK payload.
Each rebuilt variant archives its own actual APK and extracted ELF; the
original/patched source and generated patch are archived for review.
The APKs are lab artifacts, not production update packages.
Build artifact frozen before QEMU matrix.

First push on research/phr-armv5 explicitly triggers build and five
independent cases: 10A original, 10B rebuilt, 10C patched-disabled,
20L-R late, 20E-R early. Mock cases record final event and remain alive
until host timeout; this is not a real shutdown. Build errors block
dependent execution; observation reports do not impose admission gates.
Early preserves STATE_SHUTDOWN sync; late preserves native TERM/KILL,
sync and sleep. No watchdog in this increment; unexpected watchdog FD
blocks the hook. PHR30 FD transfer, process convergence, signal/FD cleanup,
root release and physical watchdog remain unimplemented. No production
workflow or historical experiment changes.
