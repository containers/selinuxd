package e2e

import (
	"context"
	"fmt"
	"io"
	"os"
	"os/exec"
	"strings"
	"time"

	//nolint:staticcheck
	. "github.com/onsi/ginkgo/v2"
	//nolint:staticcheck
	. "github.com/onsi/gomega"
)

var (
	selinuxdInAContainer  bool
	selinuxdContainerName string
)

const (
	// timeout for selinuxd to report it's ready, which installs the templates
	// first, and semodule takes long on EL8
	selinuxdReadyTimeout = 10 * time.Minute
	// default time to wait for selinuxd do an operation
	selinuxdTimeout = 10 * time.Minute
	// default interval between operations
	defaultInterval = 2 * time.Second
	// timeout of a single command, so that a hanging one fails its spec
	// instead of the whole test binary
	commandTimeout = 2 * time.Minute
	selinuxdDir    = "/etc/selinux.d"
)

func initVars() {
	if strings.EqualFold(os.Getenv("SELINUXD_IS_CONTAINER"), "yes") ||
		strings.EqualFold(os.Getenv("SELINUXD_IS_CONTAINER"), "true") {
		selinuxdInAContainer = true
		selinuxdContainerName = os.Getenv("SELINUXD_CONTAINER_NAME")
		if selinuxdContainerName == "" {
			fmt.Println("You must specify $SELINUXD_CONTAINER_NAME if running in a container")
			os.Exit(1)
		}
	}
}

// Wrapper for Gomega's Eventually function. Targeted at checking
// That the policy status will eventually reach a certain state.
func policyEventually(policy string) AsyncAssertion {
	return Eventually(func() string {
		return selinuxdctl("status", policy)
	}, selinuxdTimeout, defaultInterval)
}

func do(cmd string, args ...string) string {
	ctx, cancel := context.WithTimeout(context.Background(), commandTimeout)
	defer cancel()
	execcmd := exec.CommandContext(ctx, cmd, args...)
	output, err := execcmd.CombinedOutput()
	Expect(err).ShouldNot(HaveOccurred(),
		"The command '%s' shouldn't fail.\n- Arguments: %v\n- Output: %s", cmd, args, output)
	return strings.Trim(string(output), "\n")
}

func selinuxdctl(args ...string) string {
	if !selinuxdInAContainer {
		return do("selinuxdctl", args...)
	}
	return do("podman", append([]string{"exec", selinuxdContainerName, "selinuxdctl"}, args...)...)
}

// waitForSelinuxdToBeReady waits until selinuxd reports that it's ready and
// fails the spec after selinuxdReadyTimeout. Ginkgo v2 no longer times out
// nodes which take a Done channel.
func waitForSelinuxdToBeReady() {
	Eventually(func() string {
		return selinuxdctl("is-ready")
	}, selinuxdReadyTimeout, defaultInterval).Should(Equal("yes"))
}

func installPolicyFromReference(refPath, destPath string) {
	By(fmt.Sprintf("Installing policy from %s to %s", refPath, destPath))
	Expect(refPath).Should(BeAnExistingFile())
	ref, openErr := os.Open(refPath)
	Expect(openErr).ShouldNot(HaveOccurred())
	dest, createErr := os.Create(destPath)
	Expect(createErr).ShouldNot(HaveOccurred())
	_, copyErr := io.Copy(dest, ref)
	Expect(copyErr).ShouldNot(HaveOccurred())
}

func removePolicyIfPossible(policy string) {
	if !CurrentSpecReport().Failed() {
		By(fmt.Sprintf("Removing policy: %s", policy))
		os.Remove(policy)
	}
}
