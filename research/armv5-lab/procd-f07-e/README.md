# F07-E — Controlled exit transaction and maintenance

Frozen R02 and D05 reference. QEMU-only; original procd/kernel/RootFS and B/C/D sources remain unchanged. E is a derivative, not a production implementation.

| Case | Variable |
|---|---|
| E01a | same 4MiB cyclic writer / 256KiB/s limit as D03a, controlled exit, longer service term_timeout and convergence window |
| E01b | controlled exit, managed worker sleeps 30s after TERM, no slow disk; timing control |
| E02a | partial migration failure at /rom, pre-pivot rollback |
| E02b | post-pivot actual remount failure on missing path, before storage release |
| E03 | controlled bounded service rescans with name collisions and late registration |
| E04 | unmanaged FD holder, refusal, RAM maintenance |
| E05 | duplicate controlled request while lock held, then normal exit |
| E06 | native ubus system.reboot bypass with residual FD (negative control) |

Controlled path acquires a RAM directory lock before manual K scripts; duplicate request refuses; retained on maintenance, no automatic stale recovery or retry. Explicit operation budgets 120s RPC/service preparation and 180s total before commit; no native K runner timeout on controlled route. Budget checks are cooperative, not deadlines for blocking syscalls. Worker term_timeout120s; no forced kill by helper. Caution: procd itself may still enforce service timeouts. E01a same writer/limit but changed entry and longer timeout; simulated storage may panic independently. E01b controls elapsed-time ability without QEMU slow SCSI.

E03 uses original JSON keys, up to four rounds with a repeatable late-service injection after first scan, stops once only ubus remains; final task convergence still required. Not universal registration freeze. Service delete RPC return logged, service process disappearance independently checked. E06 intentionally enters native K path, unchanged 15s cancellation behavior despite larger helper budget.

Failure on controlled path retains a live static process using atexit (ordinary exit and nonzero returns; not SIGKILL/panic) and enters chroot of original management root when not yet pivoted; after pivot stays at RAM /. State is recorded on RAM console and /proc, not normal service recovery. No forced/lazy umount, no automated retry, no reboot on failure, no user-interactive shell. Lock retained, explicit follow-up recovery not implemented. Host timeout ends disposable guest abruptly; dirty offline storage is not proof of guest shutdown. Real Watchdog feeding/physical I/O remain separate E07 qualification. Do not infer global protection from cooperative lock: native signals, ubus reboot, kernel panic, watchdog and direct reboot paths can bypass it. All observations retained independently.
