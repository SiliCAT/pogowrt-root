# ExitRD Minimal Runtime v0.1 — 阶段研究归档

日期：2026-12-10（美国东部时间；部分串口日志使用设备自身时钟）。
性质：研究底本，不是可部署的 ExitRD，也不是正式关机实现。
关联 Layout：single-fat-loop；冻结代码基线 [init v0.1](../../../layouts/single-fat-loop/init)，归档前提交 `6488b4b6760f0738e682a04460d073529ea74cbd`，Git blob `42c3349ab9b22f36d1343cc7d4687f76d4aaf35e`。

## 目标

在单 FAT32 分区上，以 SquashFS 文件的 RO Loop 和 overlay.img 的 RW Loop 构建 OverlayFS 根目录；正常关机时完整释放引用并让内外文件系统一致收尾。保持生产机不受影响，优先使用原生能力，避免引入重型依赖和全局清理操作。

## 文档导航

- [设计底本](design-v0.1.md)：运行环境、职责分层、已验证的存储收尾顺序。
- [实测成果](evidence-l07-f04.md)：PogoWrt 原问题、Sandbox01 B–E、F01–F04 的输入与观察值、指纹及复现实验要点。
- [交接机制与续研](handoff-and-next.md)：精确 procd 源码审核、F05.02 watchdog 实测、未决约束与下一步计划。

## 冻结边界

截至本归档，B–E 及 F03–F04 在 Linux 6.12.121 amd64 的独立实验中完成，F02 的五实体文件最小运行环境在 Linux 6.12.71 ARMv5 上通过 chroot 执行验证（1260 KiB）。真实 procd PID 1 交接、硬件 watchdog 管理、真实 SquashFS RO Loop、物理 USB 和完整关机/重启尚未完成新方案的实机验收。

本目录仅收录整理后的证据与设计，不包含原始完整串口日志、构建产物或可直接部署的脚本；记录中的临时路径属于历史实验，不能直接作为生产路径。此次不改任何现有 init、内核、RootFS、procd 或 Actions 工作流。独立研究验收与仓库 AGENTS.md 规定的构建观察报告业务严格区分。
