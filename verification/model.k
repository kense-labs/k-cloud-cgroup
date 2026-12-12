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
    let paths = ["0::/\n", "0::/init.scope\n", "0::/user.slice/session-1.scope\n", "0::/system.slice/k3s.service\n", "0::/pod/agent", "1:cpu:/x\n", "0::/\n0::/nested\n", "0::relative"];
    for mask in 16 { for i in paths.len { for j in paths.len {
        var available = str("cpuacct memoryx io\n");
        if (mask & 1) != 0 { available.append("cpu\t"); }
        if (mask & 2) != 0 { available.append("cpuset  "); }
        if (mask & 4) != 0 { available.append("memory\n"); }
        if (mask & 8) != 0 { available.append("pids hugetlb"); }
        var result = cloud_cgroup::Node { "prev", "prev", false, false, false };
        let rc = cloud_cgroup::node_plan(available, paths[i], paths[j], result);
        let scoped = i == 1 || i == 2;
        let nested = j >= 2 && j <= 4;
        let code = if (mask & 7) != 7 { 7 } else if i >= 5 || (!scoped && j >= 5) { 8 } else { 0 };
        var post = result.kubelet_root[..] == "prev" && result.runtime_root[..] == "prev" && !result.io && !result.pids && !result.hugetlb;
        if code == 0 {
            let kube = if scoped || nested { "/k3s" } else { "" };
            let run = if !scoped && nested { "/k3s" } else { "" };
            post = result.kubelet_root[..] == kube && result.runtime_root[..] == run && result.pids == (mask >= 8) && result.hugetlb == result.pids && result.io;
        }
        law(n, code == 0, rc == 0, rc == code && post); n += 1;
    } } }
    let links = ["user:[4026531837]", "user:[4026532168]", "", "", "", "user:[54]", "user:[bad]", ""];
    let maps = ["", "0 0 4294967295", " 0 0 4294967295\n", "0 0 1\n", "", "0 0 4294967295", "", "1 x 4"];
    let ids = [0, 1, 0, 1, 1, 0, -1, -1];
    let selections = ["", "cpu", "pids", "pids cpu", "cpuset", "cpu cpuset", "cpuset pids", "pids cpuset cpu"];
    for j in 8 { for s in 8 { for flags in 32 {
        let writable = (flags & 1) != 0;
        let invocation = (flags & 2) != 0;
        let old_driver = (flags & 4) != 0;
        let init = (flags & 8) != 0;
        let rootless = (flags & 16) != 0;
        let ns = cloud_cgroup::namespace_id(links[j], j == 5, maps[j]);
        var result = cloud_cgroup::RuntimePlan { nested: true, systemd: old_driver, disabled: true, evacuate: false };
        let rc = cloud_cgroup::runtime_plan(ns, selections[s], writable, invocation, old_driver, if init { 1 } else { 41 }, rootless, result);
        let accepted = ids[j] >= 0;
        let nested = ids[j] == 1;
        let delegated = writable && (s == 3 || s == 7);
        let disabled = nested && !delegated;
        let driver = if disabled { old_driver } else { !nested && s >= 4 && invocation };
        var post = rc == 9 && result.nested && result.disabled && !result.evacuate && result.systemd == old_driver;
        if accepted {
            var config = str("old");
            let render = cloud_cgroup::containerd_v3(result, config);
            post = result.nested == nested && result.disabled == disabled && result.systemd == driver && result.evacuate == (init && !rootless && !nested);
            if disabled { post = post && render == 10 && config == "old"; }
            else { post = post && render == 0 && find(config, "disable_cgroup") < 0 && (find(config, "restrict_oom_score_adj = true") >= 0) == nested && (find(config, "disable_apparmor = true") >= 0) == nested && ends_with(config, if driver { "SystemdCgroup = true\n" } else { "SystemdCgroup = false\n" });
            }
        }
        law(n, accepted, rc == 0, ns == ids[j] && post); n += 1;
    } } }
}
