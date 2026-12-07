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

set -euo pipefail

source /etc/profile.d/selinuxd-env.sh

export SELINUXD_IS_CONTAINER="true"
export SELINUXD_CONTAINER_NAME="$CONTAINER_NAME"

# The binary comes from outside of the VM, see the e2e.test target of the
# Makefile, and may have lost its executable bit on the way. It runs in the
# directory of its package, like go test, the tests refer to ../data.
chmod +x ./e2e.test
cd tests/e2e
../../e2e.test -test.timeout 40m -test.v -ginkgo.v
