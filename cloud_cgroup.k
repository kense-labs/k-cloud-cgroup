namespace cloud_cgroup;
import std;
import os;
struct Snapshot { valid: bool = false, usage_usec: i64 = 0, memory: i64 = 0, memory_max: i64 = -1, pids: i64 = 0, pids_max: i64 = -1 }
struct Change { changed: bool = false, reset: bool = false, cpu_delta: i64 = 0, memory_delta: i64 = 0, pids_delta: i64 = 0 }
fn cgroup_diagnostic(rc: i64) -> const u8[:] {
    if rc == 0 { return "ok"; } if rc == 1 { return "invalid sampling parameters"; } if rc == 2 { return "missing or invalid cpu usage"; } if rc == 3 { return "invalid memory accounting"; } if rc == 4 { return "invalid process accounting"; } if rc == 5 { return "sample deadline expired"; } return "missing or unreadable cgroup file";
}
fn controllers(s: const u8[:]) -> bool {
    var cpu = false; var cpuset = false; var memory = false;
    for item in split(trim(s), 32) { if item == "cpu" { cpu = true; } else if item == "cpuset" { cpuset = true; } else if item == "memory" { memory = true; } }
    return cpu && cpuset && memory;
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
