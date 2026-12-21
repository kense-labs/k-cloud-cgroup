# k-cloud-cgroup

[English](README.md) | 简体中文

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE) [![K >= 0.8.5](https://img.shields.io/badge/K-%3E%3D0.8.5-0f766e.svg)](https://github.com/kense-labs/klang) [![版本](https://img.shields.io/badge/version-v0.2.2-1d4ed8.svg)](CHANGELOG.md) [![端到端覆盖率](https://img.shields.io/badge/E2E%20Coverage-100.00%25-16a34a.svg)](tests/e2e.k) [![形式化验证](https://img.shields.io/badge/TLC%201.7.4-PASS%20x2-16a34a.svg)](verification/README.md)

**K0996** · K 语言 **资源组统计** 纯 K 库（所属领域：开发与运维 / 云平台与编排），隶属 [Kense K 语言生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)。

## 功能简介

只读采样可信的 cgroup v2 非根目录，解析 cpu.stat、memory.current/max、pids.current/max。计数限非负 i64，max 表示无限额。相同组连续采样报告差值，CPU 回退标记重置。每文件最多 64 KiB，读取前后检查时间，不中断阻塞系统调用。不保证多个内核文件同一时刻的一致性，未覆盖 v1 或混合层次。 对 Linux 统一层次检查 cpu、cpuset、memory，根据当前进程和 PID 1 的成员路径选择 K3s 节点根目录。仅读取，不创建或迁移资源组。 Linux 用户命名空间、PID 1 迁移条件、containerd v3 cgroup 与 runc 选项。

## 架构设计

- **自包含单模块**：[`cloud_cgroup.k`](cloud_cgroup.k)（`namespace cloud_cgroup;`）提供完整的纯 K 核心实现与公开接口。
- **纯 K 零原生依赖**：100% 纯 K（`>=0.8.5`）实现，零 FFI / 零外部非 K 源码，支持 `k.kcl` + `k.lock` 离线确定性锁定。

## 安装与使用

通过最新版 K 语言包管理器（`k >= 0.8.5`）按 SemVer 语义化版本范围安装：

```sh
k add kense-labs/k-cloud-cgroup --version "^0.2.2"
k lock
k audit
```

在 K 源码中直接导入根模块使用：

```k
import cloud_cgroup;
```

完整的可运行端到端调用示例（含正常流程、错误诊断与隔离重放）请参见 [`tests/e2e.k`](tests/e2e.k)。

## 测试覆盖率与形式化验证

| 质量门禁 | 状态 | 证据文件 |
| --- | --- | --- |
| 纯 K 纯净度 | **PASS**（零 FFI、零外部非 K 代码） | [`cloud_cgroup.k`](cloud_cgroup.k) |
| 端到端测试 | **PASS**（`clang --coverage` + `llvm-cov` 实测 `.k` 源码行覆盖率 **100.00%**） | [`tests/e2e.k`](tests/e2e.k) |
| 形式化验证 | **PASS x2**（3612 项有限域观察值，TLC 1.7.4 `Prefix`/`Full` 双规模通过、`able-to-fail` 与 `escape-hatches: 0`） | [`verification/README.md`](verification/README.md) |
| 源码变异测试 | **KILLED**（单点语义变异被独立判据捕获并记录反例） | [`verification/contract.json`](verification/contract.json) |
| 包管理与演进 | **PASS**（`k lock`、`k audit`、`k build -O3 --lto --cpu=native`、`k publish --dry-run` 与消费方安装全通过） | [`k.kcl`](k.kcl) · [`CHANGELOG.md`](CHANGELOG.md) |
| 性能优化 | **PASS**（`-O3 --lto --cpu=native` 原生 LTO 编译与 BCE 边界检查消除） | [`k.kcl`](k.kcl) |


在仓库根目录执行一键本地验证：

```sh
k task ci
```

形式化验证域：五档旧 CPU、六档新 CPU、三档内存、正常及五种错误，核对重置、状态收敛、增量和出错后保留旧状态。另测目录回放、文件缺失、过期读取、整数溢出和 cpu、cpuset、memory 控制器检查。 保留 540 项，新增 1024 项控制器组合、当前进程与 PID 1 路径判定，含 scope 优先级、默认根、容器根、错误格式和失败隔离。未证明任意挂载和内核行为。 保留 1564 项，增加 2048 项（8 种空间 × 8 种控制器 × 32 种进程和环境条件）。边界 3611、3612。假设调用方准确传入目录可写性，未证明内核或容器运行时行为。 containerd 2 已删除 disable_cgroup。保留全部输入，禁用路径必须返回 10 且不修改输出。

## 版本演进与文档

本仓库严格遵循 [SemVer 2.0.0](https://semver.org/) 与 [K 生态版本演进规范](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md)。

- [变更日志](CHANGELOG.md) · [设计文档](DESIGN.md) · [接口契约](API.md) · [验收标准](ACCEPTANCE.md)

## 开源协议

本项目采用 [MIT 协议](LICENSE) 开源。
