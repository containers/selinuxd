PROJECT=selinuxd
BIN=$(BINDIR)/selinuxdctl
BINDIR=bin
POLICYDIR=/etc/selinux.d

SRC=$(shell find . -name "*.go")

GO?=go
# Expanded once, and only if unset, so that targets without Go don't run it.
ifeq ($(origin GOPATH),undefined)
GOPATH := $(shell $(GO) env GOPATH)
endif

GO_PROJECT := github.com/containers/$(PROJECT)

# External Helper variables

GOLANGCI_LINT_VERSION=2.15.0
GOLANGCI_LINT_OS=linux
ifeq ($(OS_NAME), Darwin)
    GOLANGCI_LINT_OS=darwin
endif
GOLANGCI_LINT=$(GOPATH)/bin/golangci-lint-$(GOLANGCI_LINT_VERSION)
ZEITGEIST_VERSION=0.11.0
ZEITGEIST=$(GOPATH)/bin/zeitgeist-$(ZEITGEIST_VERSION)
ZEITGEIST_REMOTE=$(GOPATH)/bin/zeitgeist-remote-$(ZEITGEIST_VERSION)
GOLANGCI_LINT_URL=https://github.com/golangci/golangci-lint/releases/download/v$(GOLANGCI_LINT_VERSION)/golangci-lint-$(GOLANGCI_LINT_VERSION)-$(GOLANGCI_LINT_OS)-amd64.tar.gz

CONTAINER_RUNTIME?=podman

IMAGE_NAME=$(PROJECT)
IMAGE_TAG=latest

IMAGE_REF=$(IMAGE_NAME):$(IMAGE_TAG)

IMAGE_REPO?=quay.io/security-profiles-operator/$(IMAGE_REF)
EL8_IMAGE_REPO?=quay.io/security-profiles-operator/$(IMAGE_NAME)-el8:$(IMAGE_TAG)
EL9_IMAGE_REPO?=quay.io/security-profiles-operator/$(IMAGE_NAME)-el9:$(IMAGE_TAG)
EL10_IMAGE_REPO?=quay.io/security-profiles-operator/$(IMAGE_NAME)-el10:$(IMAGE_TAG)
FEDORA_IMAGE_REPO?=quay.io/security-profiles-operator/$(IMAGE_NAME)-fedora:$(IMAGE_TAG)

TEST_OS?=fedora

DATE_FMT = +'%Y-%m-%dT%H:%M:%SZ'
BUILD_DATE ?= $(shell date -u "$(DATE_FMT)")

# By default the version is the latest tag in the current branch,
# if there is none, then the commit hash
VERSION := $(shell git describe --tag)
ifeq ($(VERSION),)
	VERSION := $(shell git rev-parse --short --verify HEAD)
endif

LDVARS := \
	-X $(GO_PROJECT)/pkg/version.buildDate=$(BUILD_DATE) \
	-X $(GO_PROJECT)/pkg/version.version=$(VERSION)

SEMODULE_BACKEND?=policycoreutils
ifeq ($(SEMODULE_BACKEND), semanage)
	BUILDTAGS:=semanage
endif
ifeq ($(SEMODULE_BACKEND), policycoreutils)
	BUILDTAGS:=policycoreutils
endif

# Targets

.PHONY: all
all: build

.PHONY: build
build: $(BIN)

$(BIN): $(BINDIR) $(SRC) pkg/semodule/semanage/callbacks.c
	$(GO) build -ldflags "$(LDVARS)" -tags '$(BUILDTAGS)' -o $(BIN) .

.PHONY: test
test:
	$(GO) test -tags '$(BUILDTAGS)' -race $(GO_PROJECT)/pkg/...

.PHONY: e2e
e2e:
	$(GO) test -tags '$(BUILDTAGS)' ./tests/e2e -timeout 40m -v --ginkgo.v


.PHONY: run
run: $(BIN) $(POLICYDIR)
	sudo $(BIN) daemon

.PHONY: runc
runc: image $(POLICYDIR)
	sudo $(CONTAINER_RUNTIME) run -ti \
		--privileged \
		-v /sys/fs/selinux:/sys/fs/selinux \
		-v /var/lib/selinux:/var/lib/selinux \
		-v /etc/selinux.d:/etc/selinux.d \
		$(IMAGE_REPO) daemon

$(BINDIR):
	mkdir -p $(BINDIR)

$(POLICYDIR):
	mkdir -p $(POLICYDIR)

.PHONY: verify
verify: mod-verify verify-go-lint ## Run code lint checks

.PHONY: mod-verify
mod-verify:
	@$(GO) mod verify

# The binaries name the version, so that a bump doesn't keep an older one.
# zeitgeist validates dependencies.yaml, the remote build of it also checks
# the upstreams.
$(ZEITGEIST):
	GOBIN=$(dir $@).zeitgeist-$(ZEITGEIST_VERSION) GOFLAGS= $(GO) install sigs.k8s.io/zeitgeist@v$(ZEITGEIST_VERSION)
	mv $(dir $@).zeitgeist-$(ZEITGEIST_VERSION)/zeitgeist $@
	rmdir $(dir $@).zeitgeist-$(ZEITGEIST_VERSION)

$(ZEITGEIST_REMOTE):
	GOBIN=$(dir $@).zeitgeist-remote-$(ZEITGEIST_VERSION) GOFLAGS= $(GO) install sigs.k8s.io/zeitgeist/remote/zeitgeist@v$(ZEITGEIST_VERSION)
	mv $(dir $@).zeitgeist-remote-$(ZEITGEIST_VERSION)/zeitgeist $@
	rmdir $(dir $@).zeitgeist-remote-$(ZEITGEIST_VERSION)

.PHONY: verify-dependencies
verify-dependencies: $(ZEITGEIST) ## Verify that the files refer to the versions of dependencies.yaml
	$(ZEITGEIST) validate --local-only --base-path . --config dependencies.yaml

.PHONY: verify-dependencies-upstream
verify-dependencies-upstream: $(ZEITGEIST_REMOTE) ## Check the upstreams of dependencies.yaml for updates, set GITHUB_TOKEN
	$(ZEITGEIST_REMOTE) validate --base-path . --config dependencies.yaml

.PHONY: verify-go-lint
verify-go-lint: golangci-lint ## Verify the golang code by linting
	GOLANGCI_LINT_CACHE=/tmp/golangci-cache $(GOLANGCI_LINT) run

.PHONY: golangci-lint
golangci-lint: $(GOLANGCI_LINT)

# The binary names the version, so that a bump doesn't keep an older one.
$(GOLANGCI_LINT):
	mkdir -p $(dir $@)
	curl -L --output - $(GOLANGCI_LINT_URL) | \
		tar xzO golangci-lint-$(GOLANGCI_LINT_VERSION)-$(GOLANGCI_LINT_OS)-amd64/golangci-lint > $@.tmp || \
		(echo "curl returned $$? trying to fetch golangci-lint. please install golangci-lint and try again"; rm -f $@.tmp; exit 1)
	chmod +x $@.tmp
	mv $@.tmp $@
	GOLANGCI_LINT_CACHE=/tmp/golangci-cache $@ version

.PHONY: image
image: default-image el9-image el10-image fedora-image

.PHONY: default-image
default-image:
	$(MAKE) el8-image

.PHONY: el8-image
el8-image:
	$(CONTAINER_RUNTIME) build -f images/el8/Dockerfile -t $(EL8_IMAGE_REPO) .

.PHONY: el9-image
el9-image:
	$(CONTAINER_RUNTIME) build -f images/el9/Dockerfile -t $(EL9_IMAGE_REPO) .

.PHONY: el10-image
el10-image:
	$(CONTAINER_RUNTIME) build -f images/el10/Dockerfile -t $(EL10_IMAGE_REPO) .

.PHONY: fedora-image
fedora-image:
	$(CONTAINER_RUNTIME) build -f images/fedora/Dockerfile -t $(FEDORA_IMAGE_REPO) .

.PHONY: push
push:
	$(CONTAINER_RUNTIME) push $(IMAGE_REPO)

image.tar:
	$(MAKE) $(TEST_OS)-image && \
	$(CONTAINER_RUNTIME) save -o image.tar quay.io/security-profiles-operator/$(IMAGE_NAME)-$(TEST_OS):$(IMAGE_TAG); \

# The e2e tests, compiled outside of the VM, which therefore needs no Go.
# Static, so that it runs on every distribution of the VMs.
e2e.test: go.mod $(shell find cmd pkg tests -name '*.go')
	CGO_ENABLED=0 $(GO) test -c -tags '$(BUILDTAGS)' -o $@ ./tests/e2e

.PHONY: vagrant-up
vagrant-up: image.tar e2e.test ## Boot the vagrant based test VM
	ln -sf hack/ci/Vagrantfile-$(TEST_OS) ./Vagrantfile
	# Retry in case provisioning failed because of some temporarily unavailable
	# remote resource (like the VM image)
	vagrant up || vagrant up || vagrant up
