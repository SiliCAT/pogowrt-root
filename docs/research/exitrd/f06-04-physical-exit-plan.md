# F06.04 — 首次物理退出：观察方案与执行准入（草案）

日期：2026-12-12。前置 [F06.03 实测证据](evidence-f06-03-physical-runtime.md)、[Watchdog 源码审计](audit-f06-physical-watchdog.md)。状态：方案设计，实际退出未批准。唯一首轮目标：在当前隔离物理候选上正常负载、单次受控 reboot，观察原生 Watchdog 与存储退出的实际行为。不混入 pogowrt-lab 新 RootFS、慢 I/O 注入、故障注入、halt 或反复重试。

## E00 只读准入与观察能力

补回 D01/D02 原始工作机记录、初始 clean 状态与恢复介质确认。若无法取得，记录缺证、明确后续实验结论只能是当前介质退出结果而不是从已证明 clean 基线开始的完整生命周期；不能静默豁免，需操作者另行审核批准。对当前 mounted FAT 只读复算四件冻结文件的 SHA256；不在已挂载的 FAT/EXT4 上 fsck，不卸载、不改布局、不重启以补做初始证据。确认串口独立于网线、记录完整且可保存主机接收时间，实验存储可恢复，无生产磁盘/LIO/共享依赖；关闭远程会话前保留操作者串口能力。检查实际 kernel/procd、PID1 root/cwd、storage.state/mountinfo、Loop、watchdog FD 与稳态状态无偏离；核对当前 K* 列表与服务/进程（含 DHCP Client 新增的运行期引用）。不提前手工 stop 服务以掩盖原生退出问题。

先做只读观察能力盘点，不挂载 tracefs、不写 tracing 控制文件、不直接打开 Watchdog：
```sh
echo '===== tracefs/debugfs ====='
grep -E 'tracefs|debugfs' /proc/filesystems
grep -E ' - (tracefs|debugfs) ' /proc/1/mountinfo
for p in /sys/kernel/tracing/available_events /sys/kernel/debug/tracing/available_events; do
    if [ -r "$p" ]; then
        echo "=== $p ==="
        grep -Ei 'watchdog|wdt' "$p" || true
    else
        echo "UNAVAILABLE $p"
    fi
done
echo '===== existing tracing directories ====='
for p in /sys/kernel/tracing /sys/kernel/debug/tracing; do
    if [ -d "$p" ]; then ls -ld "$p"; fi
done
echo '===== watchdog identity ====='
readlink /proc/1/exe
readlink /proc/1/root
readlink /proc/1/cwd
ubus call system watchdog '{}'
stat -L -c 'dev=%d inode=%i rdev=%t:%T' /proc/1/fd/3
cat /proc/1/fdinfo/3
echo '===== services and K scripts ====='
ls -l /etc/rc.d/K*
ubus call service list
ps w
```

tracefs/tracepoint 不存在或不可读只说明未取得当前可用证据，不宣称驱动无喂狗能力。若有适用 tracepoint，再设计可逆、短期、RAM-only 观测与独立读取方式；若不可用，选择下节短检查点设计。不得开启无限制追踪或把追踪输出写到待卸载介质。

## E01 五个观察窗口及证据强度

| 窗口 | 现有事务标志/业务 | 观察目标 |
|---|---|---|
| W0 | PREPARE / T07_CONTROLLED_ENTRY | 稳态身份与最后一次正常事件循环 |
| W1 | K脚本、服务RPC、CONVERGE、TASK_RESIDUAL | 观察控制器耗时与实际 Watchdog 是否重载；DHCP/ujail 等引用收敛 |
| W2 | COMMIT_PRE_PIVOT、COMMIT_POST_PIVOT、REVERSE_PIVOT、RELEASE | 保留 console/maps/FD 连续性，存储释放前后真实计时 |
| W3 | STORAGE_RELEASED、NATIVE_REQUESTED、native-reboot-signal、原生 procd/内核串口 | 最终原生 shutdown 到 reboot；控制器不再拥有最终动作 |
| W4 | EXIT_BLOCKED/NO_NATIVE_REQUEST/MAINTENANCE（仅若自然失败） | 记录故障位置及是否超时，不故意制造失败，不无限续喂 |

源码基线 canonical 6a67d153f97389f1e6aa76c0588388ea504d101e 的 transaction.c、exit-services.h、exit-release.h；物理 render.py（44a6414d2cd4a13a2dbbd9a382002845d9889823）只替换 guard 及说明，不改变事务算法。现有 requester ACK 仅 exec 管道关闭，不是 lock/成功。K90umount 被跳过；原生 K 脚本在控制器同步 waitpid，stop_k 先于 converge 计时 start；120/180s 是部分检查预算，不是所有阻塞 I/O 的强制 deadline。反向 pivot 后 release_layout: sync → Overlay/EXT4 RO → oldroot umount → SquashFS umount + loop0 CLR/ENXIO → EXT4 umount + loop1 CLR/ENXIO → FAT RO + umount → 两 Loop 再确认 → EXITRD_STORAGE_RELEASED → T09 snapshot → native SIGTERM(1)。只在存储释放后原生请求；不以总事务时长等同未喂狗时长。

## E02 观察实现的选择（待 E00 结果）

优先保持当前冻结控制器不改，用既有串口 markers/snapshots 及可用 trace。若无适用 trace，先独立设计实验专用短 GETTIMELEFT 检查点，考虑嵌在控制器的 PREPARE、K/服务收敛边界、反向 pivot 前后、sync/卸载/Loop/FAT 边界和原生请求前；必须单次 pidfd_getfd 短持有、验证 PID1/FD3 rdev/fsdev/inode、GETTIMEOUT/GETTIMELEFT 后立即 close，单调时间、结果与 errno，观察失败只记录不改变事务判定或自动喂狗。不得调用 SET/KEEPALIVE、直接 open 节点、长持 FD、引入常驻观察任务或额外 PID1 补丁；不把15秒 observer 插入事务，不在 shutdown 并发运行。每个探针本身也可能阻塞或增加时延，不能保证硬期限；先在独立环境审核其开销和失败行为。若需新实验二进制，独立构建、记录摘要及差异，审查运行时替换/重新部署方式后另行批准，不能悄悄更换冻结候选。没有证据表明现在就需要编写或部署新 feeder。

既有标志和离散采样可以定位阶段与部分剩余时间，不能推出完整最大未喂狗间隔；尤其 W3 原生请求后无控制器采样保障。如不能直接观察 ping，明确 W3 为串口/结果证据，不宣称连续喂狗已证明。实际 timeout25s，ubus30s，不使用30s 作为预算；25−5≈20s 只理想估算。

## E03 首次正常路径执行（尚未批准）

E00/01/02 审核后另行确认是否采用现有冻结候选或实验观察版。只有操作者授权、串口采集就绪、介质/恢复风险确认后，才从串口发出单次已有 requester 的 reboot 请求并退出所有 Live Root 会话（不要由 SSH 保持现场或让采集进程持有旧根）。不直接调用原生 reboot/halt/poweroff、kill 1 或 exit-transaction，不手工全局卸载/losetup -D，不重复请求。记录 requester handoff、lock、各阶段 marker、RPC/K返回、残余任务、maps/console、oldroot/两 Loop/FAT release 和 native request、内核及 U-Boot 串口。若失败，保留全部串口并停止人为推进，不 force fallback、不禁用或接管 Watchdog；硬件可能复位，maintenance 不是物理无限等待承诺。若发生重新启动，应利用现场独立恢复/串口能力避免自动继续挂载待检介质；需先设计 U-Boot 停留与断电安全方案，不能事后将重新启动过的介质当作首次退出离线证据。

## E04 后续 F07

独立工作机只读离线 fsck.fat -n、e2fsck -fn overlay.img（先确认真实未挂载介质并以只读路径取得文件），记录摘要、dirty/修复需求、旧/新数据指纹及实际 reboot 结果。不能事先声称 clean，不在已挂载设备上修复。重复启动及慢 I/O/失败维护/其他启动介质另行批准。当前只执行设计和 E00 只读预检，不启动退出事务。

## 2026-12-12 研究顺序调整

E00 实测：debugfs 已注册与挂载，tracefs 未观察到注册，两个 available_events 均不可读；K脚本7项（gpio_switch、dropbear、log、boot、network、sysfixtime、umount）；实际 udhcpc PID2787、ujail2874/ntpd2876，NTP 参数含172.16.16.249。四份 FAT 冻结输入 SHA256 与 D01 清单逐项一致；storage.state 16 8:1 18 7:0 19 7:1 22 0:18，mountinfo 与 B02 相同，10 ELF/1 wrapper Bind 保持。此补足当前介质文件身份，但初始离线 clean、恢复介质与截停仍待确认。没有 tracepoint 实测，不修改内核以取得 E03 证据。

操作者决定：[W01 QEMU ARMv5 Watchdog](w01-qemu-watchdog-backlog.md) 必须完成，移入慢速研究通道；[W02 通用原生退出动作](w02-native-exit-actions.md) 为当前主线。暂缓 E03 物理退出，现有实机和物理候选冻结。此前单次 reboot 观察方案为历史设计，不自动授权任何退出。W02 独立完成普通 QEMU 机制回归，后续深度 Watchdog 联合研究及 Orion 实机验收分别保留。
