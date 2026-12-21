namespace cloud_cgroup;
import std;
import os;
struct Snapshot { valid: bool = false, usage_usec: i64 = 0, memory: i64 = 0, memory_max: i64 = -1, pids: i64 = 0, pids_max: i64 = -1 }
struct Change { changed: bool = false, reset: bool = false, cpu_delta: i64 = 0, memory_delta: i64 = 0, pids_delta: i64 = 0 }
inline fn cgroup_diagnostic(rc: i64) -> const u8[:] {
    if rc == 10 { return "containerd 2 requires cgroup v2 delegation"; }
    if rc == 9 { return "unknown user namespace"; }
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
inline fn controllers(s: const u8[:]) -> bool { return (controller_mask(s) & 7) == 7; }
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
inline fn node_plan(available: const u8[:], current: const u8[:], init: const u8[:], out: Node&) -> i64 {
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
inline fn inspect_v2(ms: i64, out: Node&) -> i64 {
    return inspect_v2_from("", ms, out);
}
inline fn inspect_v2_from(root: const u8[:], ms: i64, out: Node&) -> i64 {
    if ms < 1 || ms > 60000 { return 1; }
    let until = clock_ns() + ms * 1000000;
    var available = str(""); var current = str(""); var init = str("");
    var rc = read_metric(str(root, "/sys/fs/cgroup/cgroup.controllers"), until, available); if rc != 0 { return rc; }
    if !controllers(available) { return 7; }
    rc = read_metric(str(root, "/proc/self/cgroup"), until, current); if rc != 0 { return rc; }
    let own = membership(current); if own < 0 { return 8; }
    if own == 0 || own == 3 {
        rc = read_metric(str(root, "/proc/1/cgroup"), until, init); if rc != 0 { return rc; }
    }
    return node_plan(available, current, init, out);
}
inline fn counter(s: const u8[:], allow_max: bool) -> i64 {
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
inline fn read_metric(path: const u8[:], deadline: i64, out: u8[>..]&) -> i64 {
    if clock_ns() >= deadline { return 5; }
    if stat_kind(path, false) != 1 { return 6; }
    let fd = os_reader::open(path); if fd == 0 { return 6; } defer os_reader::close(fd);
    loop {
        let n = os_reader::read(fd, out, 65537 - out.len);
        if clock_ns() >= deadline { return 5; }
        if n < 0 || out.len > 65536 { return 6; } if n == 0 { return 0; }
    }
}
inline fn sample_group(dir: const u8[:], timeout_ms: i64, state: Snapshot&, diff: Change&) -> i64 {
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

// 0 initial, 1 nested, -1 malformed or unavailable.
fn mapped_namespace(raw: const u8[:]) -> i64 {
    if raw.len == 0 { return 1; }
    let line, rest, more = split_once(raw, '\n');
    var fields: i64[3] = [0; 3];
    var count = 0;
    var start = 0;
    for i in line.len + 1 {
        if i < line.len && line[i] != 32 && line[i] != 9 {
            if !ascii::is_digit(line[i]) { return -1; }
            continue;
        }
        if i > start {
            if count == 3 { return -1; }
            let x = counter(line[start..i], false);
            if x < 0 || x > 4294967295 { return -1; }
            fields[count] = x;
            count += 1;
        }
        start = i + 1;
    }
    if count != 3 || fields[2] == 0 || fields[0] + fields[2] > 4294967295 || fields[1] + fields[2] > 4294967295 { return -1; }
    return if fields[2] == 4294967295 { 0 } else { 1 };
}
fn namespace_id(link: const u8[:], openvz: bool, mapping: const u8[:]) -> i64 {
    if link.len == 0 { return mapped_namespace(mapping); }
    if !starts_with(link, "user:[") || !ends_with(link, "]") || link.len < 8 { return -1; }
    let digits = link[6..link.len - 1];
    for c in digits { if !ascii::is_digit(c) { return -1; } }
    let inode = counter(digits, false);
    if inode <= 0 { return -1; }
    if inode == 4026531837 { return 0; }
    if openvz { return mapped_namespace(mapping); }
    return 1;
}
inline fn current_namespace(deadline: i64) -> i64 {
    return current_namespace_from("", deadline);
}
inline fn current_namespace_from(root: const u8[:], deadline: i64) -> i64 {
    var link = str("");
    if clock_ns() >= deadline { return -1; }
    let user_ns = str(root, "/proc/self/ns/user");
    let ok = readlink(user_ns, link);
    if !ok && stat_kind(user_ns, false) != 0 { return -1; }
    let vz = stat_kind(str(root, "/proc/vz"), true) == 2 && stat_kind(str(root, "/proc/bc"), true) == 0;
    if ok && (!vz || link == "user:[4026531837]") { return namespace_id(link, vz, ""); }
    var mapping = str("");
    if read_metric(str(root, "/proc/self/uid_map"), deadline, mapping) != 0 { return -1; }
    return namespace_id(link, vz, mapping);
}
struct RuntimePlan {
    nested: bool = false, disabled: bool = false, systemd: bool = false, evacuate: bool = false,
}
inline fn runtime_plan(ns: i64, available: const u8[:], writable: bool, invoked: bool, previous_systemd: bool, pid: i64, rootless_fd: bool, out: RuntimePlan&) -> i64 {
    if ns != 0 && ns != 1 { return 9; }
    if pid <= 0 || available.len > 65536 || contains(available, 0) { return 1; }
    let mask = controller_mask(available);
    let disabled = ns == 1 && (!writable || (mask & 9) != 9);
    let systemd = if disabled { previous_systemd } else { ns == 0 && (mask & 2) != 0 && invoked };
    out = RuntimePlan { nested: ns == 1, disabled: disabled, systemd: systemd, evacuate: pid == 1 && !rootless_fd && ns == 0 };
    return 0;
}
inline fn inspect_runtime(ms: i64, writable: bool, previous_systemd: bool, out: RuntimePlan&) -> i64 {
    return inspect_runtime_from("", ms, writable, previous_systemd, out);
}
inline fn inspect_runtime_from(root: const u8[:], ms: i64, writable: bool, previous_systemd: bool, out: RuntimePlan&) -> i64 {
    if ms < 1 || ms > 60000 { return 1; }
    let deadline = clock_ns() + ms * 1000000;
    let ns = current_namespace_from(root, deadline);
    if clock_ns() >= deadline { return 5; }
    if ns < 0 { return 9; }
    var available = str("");
    let rc = read_metric(str(root, "/sys/fs/cgroup/cgroup.controllers"), deadline, available);
    if rc != 0 { return rc; }
    var invocation = str("");
    var fd = str("");
    let invoked = env("INVOCATION_ID", invocation) && invocation.len > 0;
    let rootless = env("_K3S_ROOTLESS_FD", fd) && fd.len > 0;
    return runtime_plan(ns, available, writable, invoked, previous_systemd, getpid(), rootless, out);
}
// containerd 2 removed disable_cgroup. Never silently publish an ineffective switch.
inline fn containerd_v3(plan: const RuntimePlan&, out: u8[>..]&) -> i64 {
    if plan.disabled { return 10; }
    var text = str("version = 3\n[plugins.'io.containerd.cri.v1.runtime']\n");
    if plan.nested { text.append("  disable_apparmor = true\n  restrict_oom_score_adj = true\n"); }
    text.append("[plugins.'io.containerd.cri.v1.runtime'.containerd.runtimes.runc]\n  runtime_type = \"io.containerd.runc.v2\"\n");
    text.append("[plugins.'io.containerd.cri.v1.runtime'.containerd.runtimes.runc.options]\n  SystemdCgroup = ");
    text.append(if plan.systemd { "true\n" } else { "false\n" });
    out.clear(); out.append(text); return 0;
}
