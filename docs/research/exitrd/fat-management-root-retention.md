# F05.10 — FAT 承载介质在 Management Root 内部保留的可行性研究

## 研究问题

正常业务根是否必须暴露 FAT 挂载点 /boot？原有 sd-init 的 BOOT_MNT=/boot、FAT 内 boot/init 与 boot/exitrd-bootstrap.tar.gz 保持不变。仅研究早期 switch_root 后是否可让 FAT 永远留在 RAM Management Root 的 /storage/boot，正向切根后表现为 /.exitrd/storage/boot，反向切根后回到 /storage/boot。不额外移动 FAT，不增加 mount，不新增运行时状态，不改变 ROM/upper 的现有迁移及最终释放顺序。

当前 F05.09.03 第一轮 Run48936200282 已生成只有 /.exitrd 的 B RootFS（Artifact16601085109，镜像 SHA256 322f31850a71fc2a83b45076a08520f5d42f1762957435932b35f4b783c72f9a）；原有1026条路径内容、元数据、mtime 与普通构建相同。第二轮 Run48936938430 单元测试通过、普通组构建成功，但 ExitRD 组 ImageBuilder prereq-build 失败，观察未开展。本研究不依赖该扩展，也暂不修改构建体系或回退原有历史提交。若本研究成立，再收敛 Layout 静态需求为仅 /.exitrd 并移除不必要的特殊注入机制。

## 单变量工程候选

从当前已验收的 F05.09 正式运行源码复制至隔离 Host 工作区。使用已实际生成的 B RootFS，独立重建 Runtime，比较 P03 的文件摘要、符号链接、Residency 清单及去除 source 的 manifest，确保运行闭包不变。仅在实验副本修改 stage2-layout.sh（取消 boot 静态锚点及 FAT 正向迁移）、transaction.c（取消 FAT 反向迁移）、mount_root.sh（正常运行期后端路径及 FAT 身份检查）、exit-release.h（正常运行期身份检查）；构建输入摘要重新绑定。bootstrap、最终 release_layout、PID1、wrapper、ELF residency、任务收敛、原生关机信号等保持不变。

第一轮只用冻结 H02 模块化 B 内核、128MiB QEMU，执行一次完整正常启动及受控退出。沿用已验收串口与离线验收脚本，检查业务 Marker、FAT/EXT4 clean、无 needs_recovery、六个 upper 对象不存在及固件字节不变。新增独立日志核验：早期 FAT dev_t 与 mount ID、业务期 /.exitrd/storage/boot 和反向切根后 /storage/boot 对应身份一致，原生 mount_root 看到两 Loop 后端为 /.exitrd/storage/boot/openwrt/…，最终 release 看到 /storage/boot/openwrt/…，没有 FAT 独立反向迁移。任一失败保留证据，不引入兼容分支。当前仅验证正常单周期，重复生命周期、内建 A、回滚、物理环境和用户业务依赖 /boot 的情况待研究结果后决定。main、现有 Layout 正式源码及冻结产物不变。
