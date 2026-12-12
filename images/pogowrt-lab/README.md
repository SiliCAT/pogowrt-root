# PogoWrt 实验机 RootFS 配方（pogowrt-lab）

状态：已提交的实验候选，尚未完成该配方的构建与实机验收。下一阶段优先完成新配方验收，不将提交本身视为可部署认证。

以 pogowrt 为底本做最小增量衍生，唯一业务差异为 /etc/config/network 的 lan 接口从静态 IPv4 改为 DHCP Client，并删除原静态 ipaddr。保留 loopback、br-lan、eth0、原 IPv6 设置、hostname、软件包、禁用服务与防火墙。dnsmasq、odhcpd 继续禁止自动启动；不提供 DHCP Server。DHCP 获取失败时不得配置生产静态地址作为回退。

目的：避免空白实验机在首次接入网络时使用与生产实例冲突的固定地址。实验机仍需可信网络与 SSH 认证；本配方不是生产安全加固方案，也不保证任意 DHCP 网络不存在地址冲突。复用旧 upper 时其配置可能覆盖本配方；首次验收用全新可写层，并在接网前从串口确认配置与原静态地址不存在。

## 下一阶段优先业务

1. 使用既有 ImageBuilder（Run 48757046846，attempt 1）构建 image=pogowrt-lab，layout=none；核对构建日志、产物实际配置、软件包与禁用服务，保持现有报告只记录观察值的原则。
2. 与 pogowrt 对照，确认仅有预期网络配置差异（构建生成内容另按实际记录），然后在独立实验介质上验证首次启动、无旧静态地址、DHCP 获取及网关/DNS/路由。
3. 如需搭配 single-fat-loop-exitrd，另行选择 layout=single-fat-loop-exitrd 组装并验证 /.exitrd 静态锚点。新 SquashFS 摘要不同，必须生成与新输入匹配的 Runtime 和 Bootstrap；不得套用已经冻结的 F06.02 交付物，也不解除现有摘要准入。本配方提交不改变当前 ExitRD 实机实验所用的任何产物。

当前 F06.03 实验机采用原有冻结 RootFS，通过可写 overlay 修改 UCI 启用 DHCP；已经取得网络接入证据，但不是本新配方的构建/首次启动验收。

原 pogowrt、luci 配方与内核构建不变；沿用独立 RootFS/布局参数及 ImageBuilder，不引入配方继承框架。
