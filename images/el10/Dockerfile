# Copyright © 2020 Red Hat, Inc.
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

FROM registry.access.redhat.com/ubi10/ubi-minimal:latest@sha256:5d4c239582d5bb9e080ccc7f766330852edd66c3dc43dcb0f7c1d4ab39055b51 AS build

WORKDIR /work

RUN microdnf install -y \
    container-selinux \
    go-toolset \
    make \
    findutils \
    git-core && microdnf clean all

COPY . /work

RUN SEMODULE_BACKEND=policycoreutils make

FROM registry.access.redhat.com/ubi10/ubi-minimal:latest@sha256:5d4c239582d5bb9e080ccc7f766330852edd66c3dc43dcb0f7c1d4ab39055b51

# TODO(jaosorior): See if we can run this without root
USER root

LABEL name="selinuxd" \
      description="selinuxd is a daemon that listens for files in /etc/selinux.d/ and installs the relevant policies."

# The package updates since the base image, so that every build, like the
# weekly one, gets the current packages, see .github/workflows/build_image.yaml,
# also while dependabot doesn't propose a new base image digest.
# TODO(jaosorior): Remove policycoreutils once we use static linking
RUN microdnf update -y && \
    microdnf install -y policycoreutils && \
    microdnf clean all

RUN mkdir -p /usr/share/selinuxd/templates
COPY --from=build /usr/share/udica/templates/* /usr/share/selinuxd/templates/
COPY --from=build /work/bin/selinuxdctl /usr/bin/

ENTRYPOINT ["/usr/bin/selinuxdctl"]
