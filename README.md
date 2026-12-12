# k-cloud-cgroup

K0996 · 资源组统计 · **实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

只读采样可信的 cgroup v2 非根目录，解析 cpu.stat、memory.current/max、pids.current/max。计数限非负 i64，max 表示无限额。相同组连续采样报告差值，CPU 回退标记重置。每文件最多 64 KiB，读取前后检查时间，不中断阻塞系统调用。不保证多个内核文件同一时刻的一致性，未覆盖 v1 或混合层次。 对 Linux 统一层次检查 cpu、cpuset、memory，根据当前进程和 PID 1 的成员路径选择 K3s 节点根目录。仅读取，不创建或迁移资源组。 Linux 用户命名空间、PID 1 迁移条件、containerd v3 cgroup 与 runc 选项。

## 使用与验证

在消费项目运行 `k add kense-labs/k-cloud-cgroup` 和 `k lock`，然后在源码中使用 `import cloud_cgroup;`。

[实现](cloud_cgroup.k) · [端到端示例](tests/e2e.k) · [验证记录与反例](verification/README.md)

~~~sh
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
~~~

五档旧 CPU、六档新 CPU、三档内存、正常及五种错误，核对重置、状态收敛、增量和出错后保留旧状态。另测目录回放、文件缺失、过期读取、整数溢出和 cpu、cpuset、memory 控制器检查。 保留 540 项，新增 1024 项控制器组合、当前进程与 PID 1 路径判定，含 scope 优先级、默认根、容器根、错误格式和失败隔离。未证明任意挂载和内核行为。 保留 1564 项，增加 2048 项（8 种空间 × 8 种控制器 × 32 种进程和环境条件）。边界 3611、3612。假设调用方准确传入目录可写性，未证明内核或容器运行时行为。 containerd 2 已删除 disable_cgroup。保留全部输入，禁用路径必须返回 10 且不修改输出。

[设计](DESIGN.md)、[接口草案](API.md)和[验收规划](ACCEPTANCE.md)保留立项时的约定。已验证边界以当前证据为准。
