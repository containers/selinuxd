package daemon

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"testing"

	"github.com/containers/selinuxd/pkg/datastore"
	seiface "github.com/containers/selinuxd/pkg/semodule/interface"
)

// failingHandler fails every install and counts them.
type failingHandler struct {
	installs int
}

func (h *failingHandler) SetAutoCommit(bool)      {}
func (h *failingHandler) List() ([]string, error) { return nil, nil }
func (h *failingHandler) Remove(string) error     { return nil }
func (h *failingHandler) Commit() error           { return nil }
func (h *failingHandler) Close() error            { return nil }
func (h *failingHandler) Install(path string) error {
	h.installs++
	return fmt.Errorf("%w: %s", seiface.ErrCannotInstallModule, path)
}

func TestInstallActionReportsUnchangedFailedPolicy(t *testing.T) {
	dir := t.TempDir()
	ds, err := datastore.New(filepath.Join(dir, "selinuxd.db"))
	if err != nil {
		t.Fatalf("creating the datastore: %s", err)
	}
	defer ds.Close()

	policyPath := filepath.Join(dir, "broken.cil")
	if err := os.WriteFile(policyPath, []byte("(broken"), 0o600); err != nil {
		t.Fatalf("writing the policy: %s", err)
	}
	sh := &failingHandler{}
	action := newInstallAction(policyPath)

	if _, err := action.do(dir, sh, ds); !errors.Is(err, seiface.ErrCannotInstallModule) {
		t.Fatalf("expected the first install to fail, got: %v", err)
	}
	status, err := ds.Get("broken")
	if err != nil {
		t.Fatalf("getting the status: %s", err)
	}
	if status.Status != datastore.FailedStatus {
		t.Fatalf("expected the status %s, got %s", datastore.FailedStatus, status.Status)
	}

	// A repeated event for the unchanged file reports the failure again
	// without retrying.
	if _, err := action.do(dir, sh, ds); !errors.Is(err, errFailedBefore) {
		t.Fatalf("expected the unchanged policy to be reported as failed, got: %v", err)
	}
	if sh.installs != 1 {
		t.Fatalf("expected one install, got %d", sh.installs)
	}

	// A changed file gets installed again.
	if err := os.WriteFile(policyPath, []byte("(still broken"), 0o600); err != nil {
		t.Fatalf("changing the policy: %s", err)
	}
	if _, err := action.do(dir, sh, ds); !errors.Is(err, seiface.ErrCannotInstallModule) {
		t.Fatalf("expected the changed policy to be installed again, got: %v", err)
	}
	if sh.installs != 2 {
		t.Fatalf("expected two installs, got %d", sh.installs)
	}
}
