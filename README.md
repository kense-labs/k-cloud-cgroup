# k-cloud-cgroup

K0996 · 资源组统计 · **实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

只读采样可信的 cgroup v2 非根目录，解析 cpu.stat、memory.current/max、pids.current/max。计数限非负 i64，max 表示无限额。相同组连续采样报告差值，CPU 回退标记重置。每文件最多 64 KiB，读取前后检查时间，不中断阻塞系统调用。不保证多个内核文件同一时刻的一致性，未覆盖 v1 或真实 Linux 挂载。

## 使用与验证

在消费项目运行 `k add kense-labs/k-cloud-cgroup` 和 `k lock`，然后在源码中使用 `import cloud_cgroup;`。

[实现](cloud_cgroup.k) · [端到端示例](tests/e2e.k) · [验证记录与反例](verification/README.md)

~~~sh
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
~~~

五档旧 CPU、六档新 CPU、三档内存、正常及五种错误，核对重置、状态收敛、增量和出错后保留旧状态。另测目录回放、文件缺失、过期读取、整数溢出和 cpu、cpuset、memory 控制器检查。

[设计](DESIGN.md)、[接口草案](API.md)和[验收规划](ACCEPTANCE.md)保留立项时的约定。已验证边界以当前证据为准。
