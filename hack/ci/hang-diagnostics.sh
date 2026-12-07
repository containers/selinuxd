#!/usr/bin/env bash
# Copyright 2021 The Kubernetes Authors.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# Prints where selinuxdctl and the selinuxd daemon hang, as the goroutine
# stacks which Go prints on SIGQUIT, for a failed e2e job.

set -uo pipefail

source /etc/profile.d/selinuxd-env.sh

# The vDSO answers clock_gettime without a syscall only with a clocksource
# like tsc, other ones make it a syscall which seccomp filters.
echo "The clocksource: $(cat /sys/devices/system/clocksource/clocksource0/current_clocksource)"
dmesg | grep -i clocksource
echo "The threads of selinuxd, with their state, wait channel and label:"
ps -eLo pid,lwp,ppid,stat,wchan:32,label,args | grep -E 'selinuxd|semodule' | grep -v grep
echo "selinuxdctl is-ready, stopped with SIGQUIT after 20 seconds:"
podman exec "$CONTAINER_NAME" timeout -s QUIT 20 selinuxdctl is-ready 2>&1 | head -150
echo "The daemon, stopped with SIGQUIT:"
podman kill -s QUIT "$CONTAINER_NAME"
sleep 5
podman logs --tail 300 "$CONTAINER_NAME" 2>&1 | grep -v '^{"level"'
exit 0
