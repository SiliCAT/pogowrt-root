# W02 round 1 — 2026-12-12 evidence and closure

Source 9317aad69263d1fbb13651c3d2d4d197d1b4d9f6; [run 48956251158](https://github.com/SiliCAT/pogowrt-root/actions/runs/48956251158), all 9 jobs completed. Human review of actual runner logs; artifact archives not independently downloaded on the workstation.

Input artifact 16609405413 (sha256:3c52a1b393c979f11daecb350df2438b349a99902e998da6bbc0cd98faebfc06), build evidence 16609705034. RootFS 322f31850a71fc2a83b45076a08520f5d42f1762957435932b35f4b783c72f9a, initial FAT 02e15d77e502fb36b7376e0ee4094b7e11bf004730463478ea3f91f38e2f07ed, upper ceb52994f021333b23adae0ef1723e4c88182a2fe13d394cc7b98fe78b90f84f, zImage 582e6dead1232dda4d56f84d24e2ecc1e19c77dc0b354728c67f92c4003c9d30, initramfs 834f8e1062587169c213187ca4b61b7d2034fd2d1001a1bee3d614e2a4abfa0d. W02 paired init b2bca73578a27ca913c61897a04d5af251da406f2dad37d21e05cdb0b5052c1e, package e65e2f1530bfdff1ce7785483c935beb29a0c575383874aac54c400eb2d9a326. Physical renderer compilation succeeded only (no new physical delivery). W02_ACTION_FIXTURE_OK.

| Case | Job | Artifact | Outcome | FAT RC | EXT4 RC / needs_recovery | marker compare | converge+commit s |
|---|---:|---:|---|---:|---|---:|---:|
| A | 150575086839 | 16608933774 | controlled reboot | 0 | 0 / absent | 0 | 12.644 |
| B | 150575086850 | 16608869105 | controlled halt | 0 | 0 / absent | 0 | 13.749 |
| C | 150575086858 | 16608369638 | poweroff fallback to halt | 0 | 0 / absent | 0 | 13.469 |
| D | 150575086906 | 16608394322 | PREPARE failure; host quit | 1 | 0 / present | 2 | — |
| E | 150575086884 | 16609515773 | private probe then controlled reboot | 0 | 0 / absent | 0 | 13.558 |
| F | 150575086880 | 16609540223 | native reboot bypass | 1 | 0 / present | 0 | — |
| G | 150575086864 | 16608409391 | native halt bypass | 1 | 0 / present | 0 | — |
| H | 150575086957 | 16609182806 | native poweroff fallback bypass | 1 | 0 / present | 0 | — |

A/B/C/E: complete reverse pivot, maps/console, residual=0, oldroot release, both loop final ENXIO errno6, STORAGE_RELEASED then NATIVE_REQUESTED, expected kernel result. A/C post-kill op logs absent (do not infer observed RC); B/E RC0. A/E QMP guest-reset, B/C host quit after terminal kernel message +8s. True platform poweroff not demonstrated. All 8 compare-init/package/root RC0; all six inspected upper interface paths absent in actual debugfs text (debugfs RC0 alone is insufficient). D ten actual invalid requests rejected RC2/no lock, lock conflict errno17/RC1, bad storage.state triggers maintenance chroot0 before service convergence, no native request. D marker absent in read-only journal-unreplayed image; no conclusion of permanent loss. D/F/G/H FAT dirty; EXT4 reports clean superblock state and e2fsck RC0 but needs_recovery present and skipping journal recovery warning. F/G/H native actions bypass all ExitRD markers. Host quit after failure is not guest unsafe shutdown. No watchdog qualification.

E native /sbin/{reboot,halt,poweroff} symlinks ../bin/busybox, all dev:ino19:5. Scratch symlink bind RC0, both alias/target read replacement. Private mount namespace mnt:[4026532109] vs PID1 [4026531841]. Local sbin overlay RC0, inert aliases executed; procd/init/mount_root before 16:35/16:34/16:11, shadow 31:779/31:742/31:774, after normal unmount RC0 original identities restored. BusyBox19:5 unchanged. This is proof of path lookup hiding, not destruction of existing RAM mappings. Direct bind on alias rejected as a strategy. Local overlay mount must precede native binds; release its old-root reference before storage release. Actual entry routing not tested in R1.

W02.01–05a research closed within this baseline; canonical adoption remains open. W02.06 round2 only. W01 / W02.05b deferred, no physical action. No need to repeat unmodified direct action matrix or native bypass matrix.
