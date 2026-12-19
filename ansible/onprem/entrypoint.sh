#!/bin/sh
# Container plumbing only: move PID 1 out of the root cgroup so a kubelet can create its own cgroups (cgroup v2),
# the same step the upstream k3s image does. Everything else on this "host" is done by Ansible.
if [ -f /sys/fs/cgroup/cgroup.controllers ]; then
  mkdir -p /sys/fs/cgroup/init
  xargs -rn1 < /sys/fs/cgroup/cgroup.procs > /sys/fs/cgroup/init/cgroup.procs 2>/dev/null || :
  sed -e 's/ / +/g' -e 's/^/+/' < /sys/fs/cgroup/cgroup.controllers > /sys/fs/cgroup/cgroup.subtree_control || :
fi
exec "$@"
