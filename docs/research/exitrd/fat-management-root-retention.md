# F05.10 — FAT 承载介质在 Management Root 内部保留的可行性研究

## 研究问题

正常业务根是否必须暴露 FAT 挂载点 /boot？原有 sd-init 的 BOOT_MNT=/boot、FAT 内 boot/init 与 boot/exitrd-bootstrap.tar.gz 保持不变。仅研究早期 switch_root 后是否可让 FAT 永远留在 RAM Management Root 的 /storage/boot，正向切根后表现为 /.exitrd/storage/boot，反向切根后回到 /storage/boot。不额外移动 FAT，不增加 mount，不新增运行时状态，不改变 ROM/upper 的现有迁移及最终释放顺序。

当前 F05.09.03 第一轮 Run48936200282 已生成只有 /.exitrd 的 B RootFS（Artifact16601085109，镜像 SHA256 322f31850a71fc2a83b45076a08520f5d42f1762957435932b35f4b783c72f9a）；原有1026条路径内容、元数据、mtime 与普通构建相同。第二轮 Run48936938430 单元测试通过、普通组构建成功，但 ExitRD 组 ImageBuilder prereq-build 失败，观察未开展。本研究不依赖该扩展，也暂不修改构建体系或回退原有历史提交。若本研究成立，再收敛 Layout 静态需求为仅 /.exitrd 并移除不必要的特殊注入机制。

## 单变量工程候选

从当前已验收的 F05.09 正式运行源码复制至隔离 Host 工作区。使用已实际生成的 B RootFS，独立重建 Runtime，比较 P03 的文件摘要、符号链接、Residency 清单及去除 source 的 manifest，确保运行闭包不变。仅在实验副本修改 stage2-layout.sh（取消 boot 静态锚点及 FAT 正向迁移）、transaction.c（取消 FAT 反向迁移）、mount_root.sh（正常运行期后端路径及 FAT 身份检查）、exit-release.h（正常运行期身份检查）；构建输入摘要重新绑定。bootstrap、最终 release_layout、PID1、wrapper、ELF residency、任务收敛、原生关机信号等保持不变。

第一轮只用冻结 H02 模块化 B 内核、128MiB QEMU，执行一次完整正常启动及受控退出。沿用已验收串口与离线验收脚本，检查业务 Marker、FAT/EXT4 clean、无 needs_recovery、六个 upper 对象不存在及固件字节不变。新增独立日志核验：早期 FAT dev_t 与 mount ID、业务期 /.exitrd/storage/boot 和反向切根后 /storage/boot 对应身份一致，原生 mount_root 看到两 Loop 后端为 /.exitrd/storage/boot/openwrt/…，最终 release 看到 /storage/boot/openwrt/…，没有 FAT 独立反向迁移。任一失败保留证据，不引入兼容分支。当前仅验证正常单周期，重复生命周期、内建 A、回滚、物理环境和用户业务依赖 /boot 的情况待研究结果后决定。main、现有 Layout 正式源码及冻结产物不变。


## 第一轮实际结果：正常单周期通过（2026-12-12）

源码 8f8c2697a9142e08b088d6277086c80b3c2c6cba，[Run 48937676885](https://github.com/SiliCAT/pogowrt-root/actions/runs/48937676885)，Job 150514832545 全部步骤成功。实际日志已审核，Artifact ZIP 摘要来自元数据，未独立下载复算。

- 交付 Artifact 16600594830，1923689 字节，SHA256 d505c913fa6587ac35ae9909a99765ee5b7fa5ec990962f4f6d280aa8d0f203a。
- 证据 Artifact 16601445593，42592 字节，SHA256 d34689d862cf9f2f5b58741ebbd5b1fbe665a5b7adea676cba1f12039fcaa932。
- RootFS 16601085109 原始镜像 SHA256 322f31850a71fc2a83b45076a08520f5d42f1762957435932b35f4b783c72f9a，4972544 字节，仅 /.exitrd 静态锚点。新 Runtime 14 个 manifest 项，SHA256 bb1d439e2166cc81c253f733074c3e89b0711d581877319cff32994e3a08c2d2，与 P03 的文件摘要、alias、residency、去除 source 的 manifest 比较全部通过。
- boot/init SHA256 a5896e3b9d5010fc63c4eaea857df50ab23a765b8eb3c9cff1cf045a048951d6；boot/exitrd-bootstrap.tar.gz SHA256 c54adb63bab42ea239a1468b5aa30350ee09d25cdde6b456931acc2a8b1781b2。
- 早期 EXITRD_BOOT_SOURCE dev=/dev/sda mm=8:0 mount_id=18；RAM 管理根 /storage/boot RO 行 mount18 parent19；正向切根后 /.exitrd/storage/boot RW 行 mount18 parent19；事务进入时和反向切根后 /storage/boot RW 行均为 mount18 parent19，设备8:0。两个实际 loop 后端路径均为 /.exitrd/storage/boot/openwrt/…，mount_root start RC0。
- 退出阶段实际17次成功 MS_MOVE（五个普通挂载、十个 ELF、wrapper、/proc），没有独立 FAT MS_MOVE。PID1 maps/console 连续，原版最终 release_layout 不变；loop0/1 各 poll1 ENXIO，二次 ENXIO，STORAGE_RELEASED，NATIVE_REQUESTED，原生 reboot。内部 CONVERGE+COMMIT 13.206s，不是总关机时间。
- HOST_F05_RESULT state=3 steps=4/4 timeout=0 qemu_rc=0；FAT fsck0、EXT4 fsck0 clean 无 needs_recovery，init/package/root/marker cmp 全0；六个接口对象及第二 Marker 均不存在。F05_SERIAL_GATE、F05_OFFLINE_GATE、F05_STATIC_OFFLINE_GATE、F05_10_FAT_IDENTITY_GATE、F05_10_LIFECYCLE_GATE 全部 PASS。
- 原始 FAT SHA256 ba6fed666b15c8b7f9dddd9c75180a2682ea15ac84695601a6d8fe6ad52454fb，正常退出后 19bd61dd81c68848d79aed6f3ff2c8cc180567262bb24eade905a76ad9290313。

结论：在本次冻结输入及模块化 ARMv5 QEMU 正常单周期中，业务根无需 /boot 静态锚点和 FAT 挂载；FAT 可自然随 Management Root 正反切根，最终释放不需要任何新增机制。

## 第二轮：冻结交付物重复生命周期回归

不重建 ExitRD，不改运行源码，不重新打包 RootFS。新工作流固定实际已验收的交付16600594830、RootFS16601085109，并核验两个 FAT 文件及包内 Runtime SHA256。内建 A、模块化 B 各两次正常生命周期，每组用同一个 FAT，第一次退出与第二次启动间 SHA256 一致，原 Marker 读回、第二 Marker 写入并离线核验。沿用原串口、离线、FAT 身份门槛。每个周期均须通过全部门槛，新增 F05_10_REPEAT_GATE。原始第一轮工作流保持不变。

若通过，再决定是否以同一冻结产物补充回滚对照，并将已验证的四处运行源码收敛到正式 Layout；随后取消 ImageBuilder 的特殊 /boot 扩展及双锚点要求。当前仍不对物理设备、旧 upper、异常断电或依赖 /boot 的用户自定义脚本作准入结论。main 不变。
