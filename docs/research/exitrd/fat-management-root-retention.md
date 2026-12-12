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


## 第二轮实际结果：A/B 四次正常生命周期全部通过（2026-12-12）

源码 2c6f7816da11103b14cb37008eb3cb67e89e92c6，[Run 48938604065](https://github.com/SiliCAT/pogowrt-root/actions/runs/48938604065)。A Job150517855791，证据 Artifact16601556964，54538 字节，SHA256 3b3cf0c40e6f874d4cf02ee6ceccbafc092497fdfe840dc951308663c2e39556；B Job150517855444，证据 Artifact16601357862，56373 字节，SHA256 a423dea59097a4ccfdf81ab84abe6288958da5aba0a00448f8abd8a33e2a0e12。已审核实际串口与离线日志，ZIP 摘要为 GitHub 元数据，未独立下载复算。

两组 F05_10_FROZEN_INPUT_READY；实际使用交付16600594830、配套 RootFS16601085109，未重新编译 ExitRD。四次早期 mount18/8:0，Management Root 中 FAT mount18 parent19，正向切根后 /.exitrd/storage/boot 及反向切根后 /storage/boot 均 mount18 parent19。两 Loop 新路径、mount_root start RC0、PID1 maps/console 连续、双 Loop poll1 解除及重复 ENXIO、STORAGE_RELEASED、NATIVE_REQUESTED、原生 reboot 均成功。QEMU RC0 timeout0，首周期4/4、次周期6/6管理员步骤。四次 FAT/EXT4 fsck0，EXT4 clean 无 needs_recovery，init/package/root/marker cmp0，第二 Marker 离线核验通过，六个接口对象始终不存在。四次 FAT_IDENTITY_GATE PASS，两组 REPEAT_GATE PASS。

第一次退出与第二次启动 SHA256 一致：A 269acc3902906608ffcebebd4f1d9ec82080448c4a8974bac3d897aeded03afe；B 53ff280fa08a4a4225cea029babca87477843f0d1cf4c60ee6064a54eb0a59ad。最终 FAT A 411095b9fd725e68556f731ae7119502277dc1b150909f67e1b675ed244dda82；B f3c44030a51fcbe09f5192582776e5d78d19a777e508b09e94cc51a3256cee97。内部 CONVERGE+COMMIT A1 15.147/A2 15.075/B1 13.471/B2 13.572 秒，有限样本无明显回归，不作性能结论。累计五个正常周期成功；F05.10.01–02 收尾。

## F05.10.03：必要的故障边界验证（单一晚期负对照）

仅保留最晚提交点的负对照，而非重复整个 F05.08.06 两组实验。选择 B 模块化内核，同一冻结交付与 RootFS，不重建运行代码。在正常管理员会话中以 RAM 普通文件占据 /.exitrd/live-proc，令 wrapper 已迁移而 /proc 迁移失败。预期16次成功迁移（五个普通、十个 ELF、wrapper）全部逆向回滚，wrapper 首先恢复。核对 PID1 前后挂载快照，包括所有已移动对象、原根、/proc、wrapper，以及从未独立移动的 FAT 和 Management Root；FAT mount ID 与早期相同、dev_t 相同、父 ID 等于 Management Root ID，回滚前后均完全一致，业务根不存在 /boot 挂载。禁止反向切根与原生 reboot；维护接口响应并持续存活。

沿用已验收的中断介质观察方案：Host 结束 QEMU 后保留原始 FAT、原始 EXT4 摘要及检查结果，只对独立 EXT4 副本执行 journal_only，检查 clean、无 needs_recovery、六个接口不存在，原始摘要不变。该实验不宣称正常关机、全服务恢复或异常断电恢复。验收标记 F05_10_RETAINED_FAT_ROLLBACK_IDENTITY=1、F05_10_ROLLBACK_GATE=EXPECTED_BLOCK、F05_NEGATIVE_REPLAYED_OBSERVATION_GATE=PASS。原 F05.08.06 历史工作流不改；main、正式运行源码、构建体系均暂不改。通过后再收敛正式源码及单锚点构建，取消 /boot 特殊注入。物理、用户自定义 /boot 依赖及其他故障仍待独立准入。

独立回滚工具置于 exitrd-f05-fat-retained-rollback/，避免触发第一轮构建工作流；冻结候选不重建。

## F05.10.03 实测收尾（2026-12-12）

源码 f949086174e1d5a2d7464aaa4ab51d398eaa9cfa，[Run 48939332667](https://github.com/SiliCAT/pogowrt-root/actions/runs/48939332667)，Job150520198914 全步骤成功。证据 Artifact16601886025，145319 字节，SHA256 bd1cf300c669b6393cf4a422b89363978c7922bdc2ff938e79555cd3b4577f8b。实际日志已审核，ZIP 摘要为 GitHub 元数据，未独立复算。/proc MS_MOVE EINVAL22，16 次已完成迁移全部逆序回滚 RC0，wrapper 首先恢复；原根24/1、M19/24、FAT18/19 dev8:0、wrapper25/24、rom20/24、upper21/24、proc36/24，及其他已迁移对象身份全同。F05_10_RETAINED_FAT_ROLLBACK_IDENTITY=1、F05_10_ROLLBACK_GATE=EXPECTED_BLOCK；维护状态 COMMIT_PRE_PIVOT pivoted0 native_request=not_sent，查询及持续存活成功，Host stop1 非正常退出。原 FAT fsck1、EXT4 fsck0 但 needs_recovery，原 EXT4 SHA256 518e2532eadf5b373695f02e010f5b9b25d145cab4bbff0907ea73be7e89cadd。三项固件 cmp0；独立副本 journal_only RC0，后续只读 fsck0、clean 无 needs_recovery、六接口及第二 Marker 均不存在；原始两镜像摘要两次检查不变，F05_NEGATIVE_REPLAYED_OBSERVATION_GATE=PASS。五次正常周期加一个晚期负对照完成，研究范围内正式收尾，不宣称全面回滚或断电恢复。

## F05.10.04 / F05.09.03 工程收敛

直接落实已实测的四处运行源码替换；最终 release_layout 不改。正式 build-layout 固定新镜像及完整 Runtime 摘要（从已验收包提取），manifest 直接校验 source 对应镜像，避免重复固定成员摘要；直接构建必须与冻结两 FAT 文件逐字节一致。Host FILES 仅增加 /.exitrd，移除 imagebuilder.mk、MAKEFILES 特殊注入及相关观察步骤；同步更新夹具与实际打包观察要求，保留证据命名修正。重新运行原普通/ExitRD A/B 组合构建，报告保持观察性，人工比较 SHA 与冻结镜像。历史 F05.10 探针改手动触发并固定首次成功源码，避免对正式新版重复转换。其他历史工作流未全面复验。此次不泛化 build-layout 的输入契约，若新镜像不同须先分析差异；若相同可直接使用已绑定的 Runtime。正式产物仍需独立验收，main 不变；物理 Watchdog、任意 upper、旧介质及用户 /boot 依赖均不在本次范围。

## F05.10.04 正式构建实测收尾（2026-12-12）

源码 6a67d153f97389f1e6aa76c0588388ea504d101e，[Run 48939954791](https://github.com/SiliCAT/pogowrt-root/actions/runs/48939954791)，Job150522225780 全步骤成功。正式交付 Artifact16602032217，1923691 字节，SHA256 1dfde96f1938c7ddcb53e64054a9e8de301149fad8b56741096c79f866717244；独立证据 Artifact16601808043，9320 字节，SHA256 bda29a65cef3dbb981f74e9e55ef50d5d55ea6e434e5044f72b0a8ab2e3c2519。已审核实际构建及 cmp 日志，ZIP 摘要为 GitHub 元数据，未独立下载复算。F05_10_EXACT_PAYLOAD_GATE=PASS；boot/init SHA256 a5896e3b9d5010fc63c4eaea857df50ab23a765b8eb3c9cff1cf045a048951d6，boot/exitrd-bootstrap.tar.gz SHA256 c54adb63bab42ea239a1468b5aa30350ee09d25cdde6b456931acc2a8b1781b2，二者与已验收研究候选逐字节一致。配套 RootFS 与 Runtime 身份核验成功，直接构建不调用 research 变换。F05.09.03 同次单锚点 RootFS 组合构建 Run48939954816 实际 A/B 产物分别与旧冻结输入 SHA256 一致（见 recipe-layout-composition.md）。正式源码收敛及固定输入构建验收结束。

## F05.10.05 新正式交付物独立验收

不再重复四轮 A/B 与晚期回滚专项。只取本次正式 RootFS Artifact16602440796（Run48939954816）及正式 Layout Artifact16602032217（Run48939954791），校核两个 FAT 文件、RootFS、包内 Runtime 固定摘要，用同一模块化 B 内核和原有串口、离线及 FAT 身份门槛跑一次完整正常周期。验证的是新产物取件与组合链路；既有 A/B 和回滚证据基于字节等价的 payload/RootFS，仍不代表新物理环境。预期 F05_10_DIRECT_INPUT_READY、F05_10_FAT_IDENTITY_GATE=PASS、F05_10_DIRECT_DELIVERY_GATE=PASS。未修改运行源码和构建体系，不增加恢复机制，不改 main。通过后可结束当前 QEMU 工程主线，转向 F06 物理 Watchdog 的独立审计。尚有历史工作流依赖（尤其共用 exit-release.h 的旧 F03/F04 源码）、Artifact 长期保留、实际 sd-init、旧 upper 与物理准入等边界；不自动合并 main。

## F05.10.05 新正式交付物独立验收收尾（2026-12-12）

源码 0f4572293ac6fe0b2774effdeab9fa6b07303970，[Run48940348279](https://github.com/SiliCAT/pogowrt-root/actions/runs/48940348279)，Job150523527755 全步骤成功。证据 Artifact16602541398，31488 字节，SHA256 585a99e42d0170179d43cd59b4ba59f65a03c9c8ca1ef57edbc031a1761ba828。实际日志已审核，Artifact ZIP 摘要为 GitHub 元数据，未独立下载复算。实际下载正式 RootFS16602440796、Layout16602032217、H02 B 内核16579220955；F05_10_DIRECT_INPUT_READY。早期 mount18 dev8:0，进入 M 后 parent19，业务期 /.exitrd/storage/boot、反向切根 /storage/boot 均 mount18 parent19；mount_root start RC0，两个 Loop 后端新路径正确，PID1 maps/console 连续，双 Loop poll1 解除及二次 ENXIO，STORAGE_RELEASED、NATIVE_REQUESTED、原生 reboot。Host steps4/4、timeout0、QEMU RC0；FAT/EXT4 fsck0，EXT4 clean 无 needs_recovery，init/package/root/marker cmp0，六个接口路径及第二 Marker 不存在；F05_SERIAL_GATE、F05_OFFLINE_GATE、F05_STATIC_OFFLINE_GATE、F05_10_FAT_IDENTITY_GATE、F05_10_DIRECT_DELIVERY_GATE 均 PASS。FAT 启动前 SHA256 543d45d2ba46e688dc45f93257cb3c3566b597da8976d69f58118b6fb899f7fa，正常退出后 36a14d16c323aa052c544548de81ff1063d18e70ea7b8f572014112078437b63。内部 CONVERGE+COMMIT 15.266s，非完整关机时间。

F05.10.01–05 全部收尾，累计六个正常周期与一个晚期负对照；F05.09.03 单锚点组合构建结束。冻结当前 QEMU 工程输入与运行源码；不继续增加运行期机制。正式产物和 RootFS 与研究候选字节等价，证据仅限已验收输入与环境。尚未完成任意镜像绑定、历史工作流全量依赖审核、Artifact 长期保存、任意 upper 准入、异常断电及物理兼容性。main 保持不变，不解除 QEMU guard。下一阶段 [F06 物理 Watchdog 审计](audit-f06-physical-watchdog.md)。
