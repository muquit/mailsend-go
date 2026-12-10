//go:build unix

package main

import (
	"fmt"
	"os"
	"syscall"
)

// checkConfSecurity enforces permission and ownership on a config file that
// has secrets. fi comes from fstat on the opened handle.
func checkConfSecurity(path string, fi os.FileInfo) error {
	if fi.Mode().Perm()&0077 != 0 {
		return fmt.Errorf("config file %s has secrets and is accessible by other users. Run: chmod 600 %s", path, path)
	}
	if st, ok := fi.Sys().(*syscall.Stat_t); ok {
		uid := uint32(os.Geteuid())
		if st.Uid != uid && st.Uid != 0 {
			return fmt.Errorf("config file %s has secrets but is owned by another user", path)
		}
	}
	return nil
}
