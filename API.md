# Linux cgroup v2 节点检查和资源采样

inspect_v2(ms, out) 假定 Linux 使用统一层次及标准挂载点。只读 /sys/fs/cgroup/cgroup.controllers、/proc/self/cgroup，必要时读取 /proc/1/cgroup。node_plan(available, current, init, out) 接受三份文件的字节内容，供离线检查。成功返回 0 并更新 Node，失败保留旧值。缺必需控制器返回 7，成员格式无效返回 8。

- cpu、cpuset、memory 必须全部存在。pids、io、hugetlb 单独报告。控制器可用不代表已对子组启用。
- 当前路径含 .scope 时，仅将 kubelet_root 设为 /k3s。其他情况检查 PID 1。如果 PID 1 路径不是 / 或 /init.scope，则两个根均为 /k3s。空根保留默认行为。
- 只处理单行 0::/ 开头的统一层次成员记录。未实现 v1、混合模式、挂载探测、控制器委派或进程迁移。

sample_group(dir, timeout_ms, state, diff) 读取可信非根目录的 cpu.stat、memory.current、memory.max、pids.current、pids.max。超时为 1–60000 毫秒，每文件最多 64 KiB。仅在读操作之间检查时间。CPU 累计时间使用微秒，内存使用字节。无限额以 -1 表示。连续调用需对应同一组，计数回退报告 reset。多文件读取没有原子快照保证。
