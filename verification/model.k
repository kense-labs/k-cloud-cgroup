import std;
import cloud_cgroup from "..";
fn law(index: i64, expected: bool, actual: bool, post: bool) {
    print(index, " ", if expected { 1 } else { 0 }, " ", if actual { 1 } else { 0 }, " ", if post { 1 } else { 0 });
}
fn main() {
    var n = 0;
    for old in 5 { for current in 6 { for ram in 3 { for fault in 6 {
        var state = cloud_cgroup::Snapshot { true, old, 1, 100, 2, -1 }; var delta = cloud_cgroup::Change { .. }; delta.cpu_delta = 99;
        var cpu = str("usage_usec ", current, "\n");
        if fault == 1 { cpu.append("usage_usec 0\n"); } if fault == 2 { cpu.clear(); }
        let cap = if fault == 3 { "-1" } else { "100" };
        let procs = if fault == 4 { "max" } else { "2" };
        let lim = if fault == 5 { "9223372036854775808" } else { "max" };
        let rc = cloud_cgroup::update(cpu, str(ram), cap, procs, lim, state, delta);
        let ok = fault == 0;
        var post = state.usage_usec == old && state.memory == 1 && delta.cpu_delta == 99;
        if ok {
            post = state.usage_usec == current && state.memory == ram && delta.reset == (current < old) && delta.changed == (current != old || ram != 1) && delta.memory_delta == ram - 1 && delta.cpu_delta == (if current >= old { current - old } else { 0 });
        }
        law(n, ok, rc == 0, post); n += 1;
    } } } }
}
