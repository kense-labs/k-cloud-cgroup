# k-cloud-cgroup

K0996 · 资源组统计 · **v0.2.0** · K `>=0.8.5` · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

只读采样可信的 cgroup v2 非根目录，解析 cpu.stat、memory.current/max、pids.current/max。计数限非负 i64，max 表示无限额。相同组连续采样报告差值，CPU 回退标记重置。每文件最多 64 KiB，读取前后检查时间，不中断阻塞系统调用。不保证多个内核文件同一时刻的一致性，未覆盖 v1 或混合层次。 对 Linux 统一层次检查 cpu、cpuset、memory，根据当前进程和 PID 1 的成员路径选择 K3s 节点根目录。仅读取，不创建或迁移资源组。 Linux 用户命名空间、PID 1 迁移条件、containerd v3 cgroup 与 runc 选项。

## 架构与安装

公开接口与实现位于 [`cloud_cgroup.k`](cloud_cgroup.k)。

在消费项目运行以下命令安装并锁定兼容版本，随后在源码中 `import cloud_cgroup;`：

```sh
k add kense-labs/k-cloud-cgroup --version "^0.2.0"
k lock
k audit
```

## 本地验证与版本演进

[实现](cloud_cgroup.k) · [端到端测试](tests/e2e.k) · [形式化验证与反例](verification/README.md) · [变更日志](CHANGELOG.md)

```sh
k task ci
# 或分步执行：
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
k publish --dry-run
```

验证域：五档旧 CPU、六档新 CPU、三档内存、正常及五种错误，核对重置、状态收敛、增量和出错后保留旧状态。另测目录回放、文件缺失、过期读取、整数溢出和 cpu、cpuset、memory 控制器检查。 保留 540 项，新增 1024 项控制器组合、当前进程与 PID 1 路径判定，含 scope 优先级、默认根、容器根、错误格式和失败隔离。未证明任意挂载和内核行为。 保留 1564 项，增加 2048 项（8 种空间 × 8 种控制器 × 32 种进程和环境条件）。边界 3611、3612。假设调用方准确传入目录可写性，未证明内核或容器运行时行为。 containerd 2 已删除 disable_cgroup。保留全部输入，禁用路径必须返回 10 且不修改输出。

[设计](DESIGN.md)、[接口草案](API.md)与[验收规划](ACCEPTANCE.md)保留立项约定；版本演进遵循 [SemVer 2.0.0](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md)。
