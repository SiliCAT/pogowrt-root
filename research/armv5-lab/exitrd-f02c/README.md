# F02c.01–02 — ARM runtime loading and Live Root verification

Independent QEMU ARM926 128MiB, frozen lab kernel, exact F02b archive and exact frozen SquashFS. No native init/procd execution or forward pivot in this round. The host unpacks the exact archive for a bootstrap root; guest mounts a disposable FAT file, verifies and extracts that same archive into independent tmpfs, executes its /bin/sh via chroot, observes applets, then builds actual SquashFS + EXT4 OverlayFS. This is not yet the real sd-init/Layout boot flow.

Seven fresh disk experiments:
- C00 unchanged
- C01 same-size ELF content change (overwrite first byte of /sbin/procd; never execute modified ELF)
- C02 change libjson-c.so.5 alias to different literal target
- C03 higher-priority /lib/libjson-c.so.5 regular copy of genuine ELF (same bytes, different selection path)
- C04 add /etc/ld-musl-arm.path with different search order
- C05 replace absent/empty /usr/local/lib with directory symlink, no recursive deletion
- C06 change libudebug.so mode only

Host makes a simple plan from trusted manifest; F regular byte equality+mode, L literal link+mode, A absent search candidate/config, D directory or absent. Static ARM verifier uses root-relative openat and no symlink following for parent components, compares actual files against authenticated RAM reference, emits every observation and difference count. A higher-priority candidate even of identical content is a difference. No manifest version change. CLI returns 0/1/2 for matching/difference/input error; harness records RC without controlling cleanup, retry, or native boot. Reference plan is trusted, not a general untrusted-manifest parser. No concurrent live writers are in scope; verify before native services start. No claims about dlopen, arbitrary environment, dynamic linker implementation changes or all filesystem races. Applet observations are not runtime admission. Test-only PID1 cleanly releases its own disposable storage and uses reboot -f; not the ExitRD transaction, not a production design. Guest errors preserve state and host timeout; offline read-only checks independent. F02c.03–04 follow only after audit.
