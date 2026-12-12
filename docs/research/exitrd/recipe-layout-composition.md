# F05.09.03 — Layout 构建期增量注入

## 一、设计原则与组合规范

根据用户确定的方案，采用 Layout 构建期增量注入，保持 `pogowrt`、`luci` 等 RootFS 软件配方与 Layout 相互独立。

默认 `layout=none` 保持普通 RootFS 原有的内容设计、make 参数、输出路径及 Artifact 命名；仅在构建来源记录中增加 Layout 相关字段。显式选择 `single-fat-loop-exitrd` 时，在 Host 本次新复制的 FILES 文件树中创建 `/.exitrd`、`/boot` 两个权限为 0755 的空目录。目录创建属于组装操作；如与软件配方中的既有路径冲突，则报告实际创建错误，不覆盖配方数据。最终所有者归一化及打包仍由 ImageBuilder 负责。

不引入 Guest 运行期模式、不使用占位文件、不对已打包 SquashFS 做追加、不复制完整软件配方。内部输出文件名不变，ExitRD 组合的 Artifact 与证据文件名增加明确的 Layout 后缀。

## 二、实施与对照实验设计

F05.09.03.01～02 已在 `scripts/build_inputs.py`、`scripts/build-rootfs.py`、`build-rootfs.yml`（手动触发及可复用入口）与单元测试中落实。

F05.09.03.03 在两个独立 Job 中调用同一个现有组装工作流，均选择 `image=pogowrt`、相同 ImageBuilder 来源 Run 48757046846 Attempt 1。此前 RootFS Run 48826882184 的日志记录 ImageBuilder Artifact 16514817203，SHA256 为 `24d0de64296f3b46d6b0274626092fec9e9f9321752bfb8e241282eb8ec4b38c`。

比较从实际打包产物解出的文件树，记录类型、权限、所有者、子目录内容、扩展属性、文件字节数与摘要、链接与设备节点身份、Hardlink 关系，并独立记录 mtime。观察实际 Console 节点。依照 AGENTS.md，不在观察报告中自动给出验收判定或驱动工作流控制。单元测试断言只验证测试夹具及工具行为，不等于固件验收；构建及解包操作保留自身的执行错误。在取得实际证据前，不假定 ImageBuilder 一定保留空目录。

## 三、后续工作及边界

依据实际观察再开展新配套 Runtime、Layout 构建（F05.09.03.04）及完整生命周期（F05.09.03.05）。此前已验收的 P03、F05.09 固定构建输入保持不变。保持 main 不变，不开放物理部署，不复用历史 upper。既有报告继续遵循观察性规范，不改变运行源码。

---

## 四、第一轮对照实验实测补记（2026-12-12）

源码 7dd03409518f4dffbcc419698cd4ab26d22d9e5a；[Run 48936200282](https://github.com/SiliCAT/pogowrt-root/actions/runs/48936200282)。四个 Job 成功，实际单元测试 16/16。两组均实际下载同一 ImageBuilder Artifact 16514817203。已阅读实际 Job 日志及 Artifact 元数据，未独立复算 ZIP 摘要。

| 项目 | A：none | B：single-fat-loop-exitrd |
|---|---|---|
| Job | 150510051633 | 150510051721 |
| RootFS Artifact | 16600650743 | 16601085109 |
| 路径数（含根） | 1026 | 1027 |
| /.exitrd | 不存在 | 空目录，root:root，0755，无 xattr |
| /boot | 不存在 | 不存在 |
| 原有路径移除 | — | 无 |
| 原有内容/元数据、mtime 差异 | — | 无 |
| /dev/console | 字符设备 5:1，0600，root:root | 相同 |
| Hardlink 组 | 无 | 无 |

A SquashFS SHA256：`aaa183cb110590bbaeec9d1a8288e4754c9d0a16b679f7427a084cb7a3b61629`，与冻结原版字节一致。B SquashFS SHA256：`322f31850a71fc2a83b45076a08520f5d42f1762957435932b35f4b783c72f9a`。A 原生 tar.gz SHA256：`e8b4ad4f66abe022654b4e1df8dd1222c63bb86c5265045f5658d00499179e32`；B：`348edf0d0132939123547c49de82821746885af2582f614932288947ec086720`。比较证据 Artifact 16600845445，SHA256 `b031cb207865b9c00cf0619d0a74d869e7364d9cd9e6581f794985bf8922f64c`。

A 默认行为取得字节等价证据；B 实际仅新增 /.exitrd，未满足两个静态锚点的预期。F05.09.03.03 尚未收尾，不进入配套 Runtime/Layout 构建。B 组证据压缩包已按 Layout 后缀生成，但上传路径仍引用普通名称，日志明确提示找不到文件，故 B 独立组装证据 Artifact 缺失；比较报告和 B RootFS 产物仍在。另行触发的旧固定输入构建 Run 48936200211 实际字节等价门槛通过（交付 16600440944），不属于新 RootFS 验收。

## 五、第二轮最小修订：原生清理之后、镜像打包之前补入 /boot

OpenWrt v25.12.0 上游 `include/rootfs.mk` 的 `prepare_rootfs` 在复制 FILES 后明确执行 `rm -rf $(1)/boot`；ImageBuilder 顶层 `_call_image` 顺序调用 `prepare_rootfs`、`build_image`。来源：

- https://github.com/openwrt/openwrt/blob/v25.12.0/include/rootfs.mk
- https://github.com/openwrt/openwrt/blob/v25.12.0/target/imagebuilder/files/Makefile

这与第一轮观察相符。下一轮同时记录实际下载的 ImageBuilder 中上述两个源文件，以核对冻结输入与上游实现是否一致。

保持原 FILES 增量与正常 ImageBuilder 构建流程；仅 ExitRD 组合在 Host 向新解包的 ImageBuilder 工作目录复制一份 Layout 专属的外部 Makefile（`imagebuilder.mk`），通过 GNU Make 的原生 MAKEFILES 加载机制，为顶层 `build_image` 添加一个前置目标。在原生 prepare_rootfs 清理完成后、镜像生成前重新提供 /boot 空目录；如果设置了 SOURCE_DATE_EPOCH，则沿用其时间戳。普通构建不加载此文件。不改 OpenWrt 或 ImageBuilder 原始 Makefile、不关闭原生清理规则、不新增 Guest 状态、不后置重打包。现阶段是待实测的 Host 集成候选；若实际 ImageBuilder 存在进一步清理或目标不兼容，保留真实观察，不自动切换其他机制。

同步修正证据上传路径，使其与生成文件名称使用同一 BUILD_LABEL。增加递归 make 测试夹具，确认原生清理先于静态目录补入，并确认普通分支行为不变。重新运行相同 A/B 对照；全部观察项目与前一轮一致，保留原始失败差异。报告仍然不输出固件合格判定。既有冻结运行产物与 main 不变。

## 六、F05.10 研究结论与最终收敛

第二轮 Run48936938430 的普通组成功，ExitRD 组在原生 prereq-build 失败，未完成打包观察；不再尝试完善该扩展。F05.10 已证明 FAT 始终保留于 Management Root 可完成五次正常周期及晚期回滚，不需要业务根 /boot。详细见 [FAT 承载介质内聚化](fat-management-root-retention.md)。现行 Layout 静态增量仅为 /.exitrd（0755 空目录）；删除 imagebuilder.mk 与 MAKEFILES 机制，保留原生 ImageBuilder 流程和证据命名修正。重新开展普通/ExitRD 对照，观察新增路径预期仅 /.exitrd、/boot 不注入、原有文件树不变。第一轮普通与 ExitRD 镜像已经得到字节摘要，本次观察后再决定是否能复用严格匹配的 Runtime/交付绑定。观察报告不自动作实机验收结论。

## 七、单锚点正式组合构建实际验收（2026-12-12）

源码 6a67d153f97389f1e6aa76c0588388ea504d101e，[Run 48939954816](https://github.com/SiliCAT/pogowrt-root/actions/runs/48939954816)，四个 Job 全部成功，17/17 单元测试通过（含默认组合、不覆盖配方路径、不加载特殊 Make 扩展）。A Job150522299831 与 B Job150522299846 均使用 ImageBuilder Artifact16514817203（Run48757046846 Attempt1）。观察 Job150522644538 从实际 SquashFS 解包：A 1026、B 1027 路径；唯一新增 /.exitrd，空目录、0755、root:root、无 xattr；/boot 两组均不存在；无移除、无原路径内容/元数据/mtime 差异、无无法检查路径、无 hardlink 组；console 0600 root:root 字符设备5:1 相同。原有目录子项差异仅根增加 .exitrd。

| 产物 | A：none | B：single-fat-loop-exitrd |
|---|---|---|
| RootFS Artifact | 16602381235 | 16602440796 |
| Artifact SHA256 | dd0cdf05f1eef82cbcbb645ea44973158cda42ddf80fc11e62205bcb17a991e3 | 3a071bb9331ac7241796ba30855b9a7f30ef1fda35a18fcefa54e215b3209ed0 |
| SquashFS SHA256 | aaa183cb110590bbaeec9d1a8288e4754c9d0a16b679f7427a084cb7a3b61629 | 322f31850a71fc2a83b45076a08520f5d42f1762957435932b35f4b783c72f9a |
| 原生 tar.gz SHA256 | e8b4ad4f66abe022654b4e1df8dd1222c63bb86c5265045f5658d00499179e32 | 348edf0d0132939123547c49de82821746885af2582f614932288947ec086720 |
| 组装证据 Artifact | 16601618631 | 16602136369 |
| 证据 SHA256 | 98ace6174bbcad9942fd6791f984ed6d011fda1b62eb1fa1ba98c034a0211a15 | 034556d325f3993e3e34769c7d93ce2ab1947a9759bd504c0bcc73dcefcb6bdc |

比较证据 Artifact16602645322，SHA256 4ff6ca79633843345ff2f41fef2d242cecb447bcb005c0b2106b8e449bc816f8。已人工审核实际报告；ZIP 摘要为 GitHub 元数据，未独立复算。A/B 的实际 SquashFS 和原生 tar.gz SHA256 均与第一轮相应镜像一致；B 正是 F05.10 五次正常周期及故障回滚使用的镜像内容。两组组装证据上传成功，先前命名错误已解决。F05.09.03 的单锚点组装及对照验收完成；不需要重新生成不同 Runtime，现有严格匹配输入仍有效。与 Run48939954791 正式 Layout 两个字节等价的 FAT 文件一起进入 F05.10.05 新交付物独立验证。此结论限定固定 pogowrt/ImageBuilder，luci 只做夹具验证，未实际构建；任意 RootFS 的通用输入绑定及物理准入未完成。
