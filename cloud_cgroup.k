namespace cloud_cgroup;
import std;
import os;
struct Snapshot { valid: bool = false, usage_usec: i64 = 0, memory: i64 = 0, memory_max: i64 = -1, pids: i64 = 0, pids_max: i64 = -1 }
struct Change { changed: bool = false, reset: bool = false, cpu_delta: i64 = 0, memory_delta: i64 = 0, pids_delta: i64 = 0 }
fn cgroup_diagnostic(rc: i64) -> const u8[:] {
    if rc == 7 { return "cpu, cpuset or memory not available"; } if rc == 8 { return "invalid unified cgroup membership"; }
    if rc == 0 { return "ok"; } if rc == 1 { return "invalid sampling parameters"; } if rc == 2 { return "missing or invalid cpu usage"; } if rc == 3 { return "invalid memory accounting"; } if rc == 4 { return "invalid process accounting"; } if rc == 5 { return "sample deadline expired"; } return "missing or unreadable cgroup file";
}
struct Node {
    kubelet_root: u8[..4] = "",
    runtime_root: u8[..4] = "",
    pids:         bool    = false,
    io:           bool    = false,
    hugetlb:      bool    = false,
}
fn controller_mask(raw: const u8[:]) -> i64 {
    if raw.len > 65536 { return 0; }
    var mask = 0; var start = 0;
    for i in raw.len + 1 {
        if i < raw.len && raw[i] != 32 && raw[i] != 9 && raw[i] != 10 && raw[i] != 13 {
            if raw[i] == 0 { return 0; }
            continue;
        }
        let word = raw[start..i]; start = i + 1;
        if word == "cpu" { mask |= 1; }
        if word == "cpuset" { mask |= 2; }
        if word == "memory" { mask |= 4; }
        if word == "pids" { mask |= 8; }
        if word == "io" { mask |= 16; }
        if word == "hugetlb" { mask |= 32; }
    }
    return mask;
}
fn controllers(s: const u8[:]) -> bool { return (controller_mask(s) & 7) == 7; }
fn membership(raw: const u8[:]) -> i64 {
    if raw.len < 4 || raw.len > 65536 || raw[..4] != "0::/" || contains(raw, 0) { return -1; }
    let stop = if raw[raw.len - 1] == 10 { raw.len - 1 } else { raw.len };
    let path = raw[3..stop];
    if contains(path, 10) || contains(path, 13) { return -1; }
    if path == "/" { return 0; }
    if path == "/init.scope" { return 1; }
    if find(path, ".scope") > 0 { return 2; }
    return 3;
}
fn node_plan(available: const u8[:], current: const u8[:], init: const u8[:], out: Node&) -> i64 {
    let mask = controller_mask(available);
    if (mask & 7) != 7 { return 7; }
    let own = membership(current); if own < 0 { return 8; }
    var next = Node { pids: (mask & 8) != 0, io: (mask & 16) != 0, hugetlb: (mask & 32) != 0, .. };
    if own == 1 || own == 2 {
        next.kubelet_root = "/k3s";
    } else {
        let pid1 = membership(init); if pid1 < 0 { return 8; }
        if pid1 > 1 { next.kubelet_root = "/k3s"; next.runtime_root = "/k3s"; }
    }
    out = next; return 0;
}
fn inspect_v2(ms: i64, out: Node&) -> i64 {
    if ms < 1 || ms > 60000 { return 1; }
    let until = clock_ns() + ms * 1000000;
    var available = str(""); var current = str(""); var init = str("");
    var rc = read_metric("/sys/fs/cgroup/cgroup.controllers", until, available); if rc != 0 { return rc; }
    if !controllers(available) { return 7; }
    rc = read_metric("/proc/self/cgroup", until, current); if rc != 0 { return rc; }
    let own = membership(current); if own < 0 { return 8; }
    if own == 0 || own == 3 {
        rc = read_metric("/proc/1/cgroup", until, init); if rc != 0 { return rc; }
    }
    return node_plan(available, current, init, out);
}
fn counter(s: const u8[:], allow_max: bool) -> i64 {
    let v = trim(s); if allow_max && v == "max" { return -1; }
    if v.len == 0 { return -2; } var x = 0;
    for c in v {
        if c < 48 || c > 57 { return -2; }
        let d = (c as i64) - 48;
        if x > (9223372036854775807 - d) / 10 { return -2; }
        x = x * 10 + d;
    }
    return x;
}
fn update(cpu: const u8[:], mem: const u8[:], cap: const u8[:], procs: const u8[:], limit: const u8[:], state: Snapshot&, diff: Change&) -> i64 {
    var usage: i64 = -1;
    for row in split(cpu, 10) {
        let key, value, found = split_once(trim(row), 32);
        if key == "usage_usec" {
            if !found || usage >= 0 { return 2; }
            usage = counter(value, false); if usage < 0 { return 2; }
        }
    }
    if usage < 0 { return 2; }
    let m = counter(mem, false); let mc = counter(cap, true); if m < 0 || mc < -1 { return 3; }
    let p = counter(procs, false); let pc = counter(limit, true); if p < 0 || pc < -1 { return 4; }
    var next = Change { .. }; next.changed = true;
    if state.valid {
        if state.usage_usec < 0 || state.memory < 0 || state.pids < 0 { return 1; }
        next.reset = usage < state.usage_usec;
        if !next.reset { next.cpu_delta = usage - state.usage_usec; }
        next.memory_delta = m - state.memory; next.pids_delta = p - state.pids;
        next.changed = usage != state.usage_usec || m != state.memory || p != state.pids || mc != state.memory_max || pc != state.pids_max;
    }
    state = Snapshot { true, usage, m, mc, p, pc }; diff = next; return 0;
}
fn read_metric(path: const u8[:], deadline: i64, out: u8[>..]&) -> i64 {
    if clock_ns() >= deadline { return 5; }
    if stat_kind(path, false) != 1 { return 6; }
    let fd = os_reader::open(path); if fd == 0 { return 6; } defer os_reader::close(fd);
    loop {
        let n = os_reader::read(fd, out, 65537 - out.len);
        if clock_ns() >= deadline { return 5; }
        if n < 0 || out.len > 65536 { return 6; } if n == 0 { return 0; }
    }
}
fn sample_group(dir: const u8[:], timeout_ms: i64, state: Snapshot&, diff: Change&) -> i64 {
    if dir.len == 0 || contains(dir, 0) || timeout_ms < 1 || timeout_ms > 60000 { return 1; }
    let end = clock_ns() + timeout_ms * 1000000;
    var cpu = str(""); var mem = str(""); var cap = str(""); var procs = str(""); var limit = str("");
    var rc = read_metric(str(dir, "/cpu.stat"), end, cpu); if rc != 0 { return rc; }
    rc = read_metric(str(dir, "/memory.current"), end, mem); if rc != 0 { return rc; }
    rc = read_metric(str(dir, "/memory.max"), end, cap); if rc != 0 { return rc; }
    rc = read_metric(str(dir, "/pids.current"), end, procs); if rc != 0 { return rc; }
    rc = read_metric(str(dir, "/pids.max"), end, limit); if rc != 0 { return rc; }
    return update(cpu, mem, cap, procs, limit, state, diff);
}
