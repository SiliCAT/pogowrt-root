# H02.05 — six startup controls and H02 closeout

Source 15858f414c825cb7158d33bba6a8d7a2b834412a, [run48910321440](https://github.com/SiliCAT/pogowrt-root/actions/runs/48910321440), all six jobs success. Exact H02.04 delivery16580429847, unchanged rootfs and two frozen lab kernels. Reviewed actual serial logs and job results; artifact archive digests not independently downloaded.

|Case|Job|Artifact|Result|FAT before/after|
|---|---:|---:|---|---|
|A|150423720439|16588517339|native procd init, all 12 markers ordered|changed (host stop)|
|B|150423720154|16587387705|modular CRC32C ready before and after switch_root, both loops, native procd init|changed (host stop)|
|C|150423720302|16588331956|prepare-loop RC1|identical|
|D|150423720303|16588137129|prepare-filesystems RC255|identical|
|E|150423720325|16587207926|preloaded one role, prepare-loop RC1|identical|
|F|150423720471|16587532673|ext4 registered, CRC32C omitted, alias and generic lookup fail, prepare-crc32c RC255|identical|

A/B both 10 ELF bind roles, forward pivot, console ready. C/D/E/F no switch_root, no stage2 ready. Whole FAT SHA256 C effbfb23700d4bcc3db2415467e91d20227ed86b7dc8fbe29dc3511b2e647639; D 8c28a2878374045ef5dcda58a21454526d33c0db48da9e82d09a8d11d2354b2d; E f895e66112ce78a7d56b061fb31adc46210d4c4225a54ab34c5119ca0f7af3e2; F b2a072387ad3915c21596781b3a9d96fd74ef6356a01f562a46718a0a62b2e4f. H02 startup compatibility complete for frozen QEMU inputs. No claim of full exit or physical admission. Original early module files are not copied to M. No memory economics optimization in this increment.

## F05.06 first-cycle independent lifecycle

Use same exact H02.04 artifact and H02.05 A/B preparation. No package repack, hooks, guest source modifications or direct internal transaction call. Host activates native serial askfirst and waits for shell prompt; native logread init-complete gate, writes and verifies marker, calls public /sbin/exitrd reboot, exits administrator shell. Capture exec handoff, real transaction lock, convergence, continuity, reverse pivot, normal release, repeated ENXIO and native reboot with QEMU exit0 (not host termination). Independent offline checks FAT/EXT4 fsck0, clean EXT4 and no needs_recovery, literal marker, exact boot/init/package/squashfs bytes. First cycle only; repeated boot remains separate. Native console interaction and request process/session convergence not yet observed with this exact delivery; may need diagnostic follow-up. Physical tmpfs /dev and watchdog remain open.
