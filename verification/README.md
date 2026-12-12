# 有限域契约验证

- 实现提交 `015d23495eaf199491176eb7cbce1f3218a55d04`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为只读采样可信的 cgroup v2 非根目录，解析 cpu.stat、memory.current/max、pids.current/max。计数限非负 i64，max 表示无限额。相同组连续采样报告差值，CPU 回退标记重置。每文件最多 64 KiB，读取前后检查时间，不中断阻塞系统调用。不保证多个内核文件同一时刻的一致性，未覆盖 v1 或混合层次。 对 Linux 统一层次检查 cpu、cpuset、memory，根据当前进程和 PID 1 的成员路径选择 K3s 节点根目录。仅读取，不创建或迁移资源组。 Linux 用户命名空间、PID 1 迁移条件、containerd v3 cgroup 与 runc 选项。
- [独立判据及枚举](model.k) 生成 3612 个观察值，期望为真的有 1688 个，为假的有 1924 个。
- 输入边界为五档旧 CPU、六档新 CPU、三档内存、正常及五种错误，核对重置、状态收敛、增量和出错后保留旧状态。另测目录回放、文件缺失、过期读取、整数溢出和 cpu、cpuset、memory 控制器检查。 保留 540 项，新增 1024 项控制器组合、当前进程与 PID 1 路径判定，含 scope 优先级、默认根、容器根、错误格式和失败隔离。未证明任意挂载和内核行为。 保留 1564 项，增加 2048 项（8 种空间 × 8 种控制器 × 32 种进程和环境条件）。边界 3611、3612。假设调用方准确传入目录可写性，未证明内核或容器运行时行为。 containerd 2 已删除 disable_cgroup。保留全部输入，禁用路径必须返回 10 且不修改输出。
- 契约文件 SHA-256 为 `43186b220d56ad55640aeac0bc0ee36b446b28735ce4bc6fdf332e4a7e6e70a6`。

## 结果

```text
states: 7223 generated, 3612 distinct, 0 left on queue, depth 2
actions (times enabled): Done=3611 Evaluate=3611
VERDICT: PASS
states: 7225 generated, 3613 distinct, 0 left on queue, depth 2
actions (times enabled): Done=3612 Evaluate=3612
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `if plan.disabled { return 10; }` 改为 `if plan.disabled { return 0; }` 后，第 1820 号观察值出现反例。预期 1，实际 1，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
