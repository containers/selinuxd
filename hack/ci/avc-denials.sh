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

# Prints the SELinux denials of the VM, for example of the selinuxd.process
# type of daemon-secure.sh, see security/selinuxd.cil.

set -uo pipefail

# auditd takes the records from the kernel log, if it runs.
if [[ -f /var/log/audit/audit.log ]]; then
    grep -E 'type=(AVC|USER_AVC|SELINUX_ERR)' /var/log/audit/audit.log |
        sed 's/audit([^)]*)//; s/pid=[0-9]* //' | sort | uniq -c
fi
dmesg | grep -E 'avc:  denied|SELINUX_ERR' | sed 's/^\[[^]]*\] //' | sort | uniq -c
exit 0
