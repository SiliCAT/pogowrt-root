# ExitRD Research Workflow v0.1

独立研究区，关联 [ExitRD Minimal Runtime v0.1](../../docs/research/exitrd/README.md)。不进入正式 Kernel、RootFS、Layout 或生产机部署业务。Sandbox01 的 F05.03 首次尝试停在 cc 预检，未建立实验目录；改用 GitHub Actions 编译及研究。

| 步骤 | 职责 |
|---|---|
| R01 | Runner 环境观察：工具、内核、文件系统、namespace、loop、sudo；只采集，不自动修复。 |
| R02 | 严格编译 amd64 C 原型，保留编译退出状态。 |
| R03 | F05.03.01–06，S01–S06 独立主动实验，最终汇总实验断言。 |
| R04 | 独立观察 ELF、依赖、大小及 SHA256，不作准入结论。 |
| R05 | 打包源码、实际产物、日志、提交身份及校验值，保留执行权限；失败也尝试交付证据。 |

工作流仅 workflow_dispatch，ubuntu-24.04 标准 VM，contents: read；正式工作流不引用本目录。R01 的观察不能替代主动实验。第一轮不分配 Loop、不执行 pivot_root、不交叉编译、不访问真实 Watchdog。

## F05.03.01–06

独立 Mount/PID Namespace；launcher 与 supervisor 均 PID=1，mount namespace 与外部不同。模拟 procd STATE_HALT 的 SIGCHLD=SIG_IGN；跨 exec 继承后恢复默认 SIGCHLD 并清空信号屏蔽。FD3 为新建普通文件，FD4 CLOEXEC，FD5 及以上显式关闭，worker 关闭 FD3。非阻塞 waitpid；每秒记录单调时钟模拟 keepalive，至少三次，相邻间隔 1000–2000ms；独立核对文件实际时间戳。

| Case | Worker | 请求 | 预期 RC | 模拟动作 |
|---|---|---|---:|---|
| S01 | 正常退出 | reboot | 0 | reboot |
| S02 | 正常退出 | halt | 0 | halt |
| S03 | 正常退出 | poweroff | 0 | poweroff |
| S04 | exit(7) | poweroff | 20 | NONE |
| S05 | pause，3.5s 超时，仅终止实验直接子进程 | halt | 21 | NONE |
| S06 | 自身 SIGKILL | reboot | 20 | NONE |

只输出 MOCK_FINAL_ACTION，不调用 reboot/halt/poweroff 或真实设备。实验 PID1 可以退出，正式 PID1 不可退出。模拟阻塞可杀死，不是 D 状态；stdout/文件写入自身也可能阻塞。真实喂狗、故障策略、F05.03.07（结合 F04 的根切换与存储链）、procd 补丁、ARMv5 ABI 与实机验收均待研究。

交付包解压后，在 exitrd-evidence 目录执行 bash source/tests/run-supervisor-lab.sh ./supervisor-lab ./local-results，可在兼容 amd64 环境独立回归；先核对 SHA256、ELF 和 glibc 版本。需 root 或免交互 sudo/unshare，不在生产机执行。外部 timeout 限制各组运行时间。

遵守 AGENTS.md：R01/R04 仅记录事实及缺失原因，不作为门禁；R03 是独立主动研究测试。结论待实际日志审核后归档。
