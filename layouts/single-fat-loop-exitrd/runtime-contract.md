# F02b Runtime Bundle v1 — host construction contract

Scope: build-time selection from the exact extracted PogoWrt RootFS, ARMv5 little-endian musl EABI5. Not a bootable runtime or deployment package. No target ELF execution and no hardcoded library-version list in generator. Source extraction and image SHA association are established by the workflow; the CLI requires its caller to supply a fresh extraction of the specified image, not an arbitrary merged tree.

Two entrypoint roles: residency /sbin/init and /sbin/procd; tool /bin/busybox and /bin/sh. Recursive PT_INTERP and DT_NEEDED closure; regular ELF entities and literal symlink chains preserved (absolute link targets interpreted inside guest). Shared objects may have both roles. Tool-only entities are not R02 bind candidates. Initial resolver models default musl /lib:/usr/local/lib:/usr/lib or the actual ld-musl-arm.path file. LD_LIBRARY_PATH, RPATH/RUNPATH, arbitrary dynamic loads, directory symlinks, unsupported ABI/CPU attributes and non-simple path names are outside scope; no automatic fallback. Absent CPU attribute recorded rather than taken as proof of instruction compatibility. Does not establish that arbitrary libraries built with unsupported instructions are safe. No target-side compiler/Python dependency intended.

Archive structure:

    runtime.tar.gz
      manifest.json       schema, image SHA256/size, entrypoints, paths, roles, mode, ELF metadata
      files.sha256        relative regular-file checksums
      aliases.tsv         absolute guest alias + literal target
      residency.list      sorted absolute physical ELF paths (R02 bind candidates)
      root/               native file paths and symlinks

Archive metadata deterministic uid/gid/mtime, directory modes normalized. Payload only closure, not init, stage2, storage helper, transaction or maintenance program. Bundle stored as independent Actions artifact for now; FAT placement not fixed. No need to modify normal rootfs build. At next stage, verify the actual merged root before binding (regular file vs symlink, path identity, literal target, bytes/hash/mode, loader config presence and contents, no unexpected overrides). SHA list alone is not sufficient; link traversal and live-root checks must be implemented and qualified in F02c. Manifest SHA bound to selected trusted source; no signature infrastructure claimed. RAM tool execution, applet availability, and dynamic loading beyond declared closure are separate runtime evidence.

Workflow independently generates A/B from separately extracted frozen image, records actual archive hashes, manifest hashes, payload bytes and source/payload path observations. Historical ten-object list is used only in report for comparison. Unit tests check generator implementation with synthetic fixtures; no firmware pass/fail label. Archive and report uploaded separately; no report-driven repair/retry or production admission. Fresh source extraction -no-xattrs matches prior lab; extended attributes/capabilities outside initial bundle scope. No changes to existing layouts, kernel, sd-init or historical research.
