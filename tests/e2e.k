import std;
import cloud_cgroup from "..";
import os;
fn main() {
    let dir = str("cgroup-", random_seed()); assert(make_dir(dir)); defer delete_dir(dir);
    let files = ["cpu.stat", "memory.current", "memory.max", "pids.current", "pids.max"];
    let values = ["user_usec 7\nusage_usec 10\nsystem_usec 3\n", "4096\n", "max\n", "3\n", "100\n"];
    for i in 5 { assert(write_file(str(dir, "/", files[i]), values[i])); }
    var state = cloud_cgroup::Snapshot { .. }; var diff = cloud_cgroup::Change { .. };
    assert(cloud_cgroup::controllers("cpuset cpu io memory pids\n") && !cloud_cgroup::controllers("cpuset memory"));
    assert(cloud_cgroup::sample_group(dir, 1000, state, diff) == 0 && state.memory_max == -1 && diff.changed);
    assert(cloud_cgroup::sample_group(dir, 1000, state, diff) == 0 && !diff.changed);
    assert(write_file(str(dir, "/cpu.stat"), "usage_usec 20\n") && write_file(str(dir, "/memory.current"), "1024"));
    assert(cloud_cgroup::sample_group(dir, 1000, state, diff) == 0 && diff.cpu_delta == 10 && diff.memory_delta == -3072);
    assert(delete_file(str(dir, "/pids.max")));
    assert(cloud_cgroup::sample_group(dir, 1000, state, diff) == 6 && state.usage_usec == 20 && diff.cpu_delta == 10);
    var unused = str(""); assert(cloud_cgroup::read_metric(str(dir, "/cpu.stat"), 0, unused) == 5);
    assert(cloud_cgroup::counter("9223372036854775807", false) == 9223372036854775807 && cloud_cgroup::counter("9223372036854775808", false) == -2);
    for i in 4 { assert(delete_file(str(dir, "/", files[i]))); }
    var plan = cloud_cgroup::Node { .. };
    let available = "cpu\tmemory cpuset pids";
    assert(cloud_cgroup::node_plan(available, "0::/user.slice/login.scope\n", "", plan) == 0 && plan.kubelet_root[..] == "/k3s" && plan.runtime_root.len == 0);
    assert(cloud_cgroup::node_plan(available, "0::/system.slice/k3s.service", "0::/guest", plan) == 0 && plan.runtime_root[..] == "/k3s");
    assert(cloud_cgroup::node_plan("cpu cpuset", "0::/", "0::/", plan) == 7 && plan.runtime_root[..] == "/k3s");
    assert(cloud_cgroup::inspect_v2(0, plan) == 1 && plan.runtime_root[..] == "/k3s");
    var cfg = cloud_cgroup::RuntimePlan { .. };
    assert(cloud_cgroup::runtime_plan(0, available, true, true, false, 1, false, cfg) == 0 && cfg.evacuate && cfg.systemd);
    assert(cloud_cgroup::inspect_runtime(0, true, false, cfg) == 1 && cfg.evacuate && cfg.systemd);
    assert(cloud_cgroup::runtime_plan(1, "cpu pids", false, false, false, 1, false, cfg) == 0);
    var config = str("unchanged");
    assert(cloud_cgroup::containerd_v3(cfg, config) == 10 && config == "unchanged");
    assert(cloud_cgroup::runtime_plan(1, "cpu pids", true, true, true, 1, false, cfg) == 0);
    assert(cloud_cgroup::containerd_v3(cfg, config) == 0 && find(config, "disable_cgroup") < 0 && find(config, "SystemdCgroup = false") > 0);
    assert(!cfg.evacuate && !cfg.disabled && !cfg.systemd && cfg.nested);
    assert(cloud_cgroup::mapped_namespace("0 1001 1\n1 231072 65536\n") == 1);
    assert(cloud_cgroup::mapped_namespace("0 1 4294967295") == -1);
    assert(cloud_cgroup::namespace_id("user:[4026531837]", true, "") == 0);
    assert(cloud_cgroup::namespace_id("user:[22]", true, "0 0 4294967295") == 0);
    assert(cloud_cgroup::namespace_id("user:[22]", false, "0 0 4294967295") == 1);
    print("E2E OK");
}
