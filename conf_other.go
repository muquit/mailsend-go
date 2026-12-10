//go:build !unix

package main

import "os"

// No POSIX mode bits or uids here (Windows). Use NTFS ACLs.
func checkConfSecurity(path string, fi os.FileInfo) error {
	return nil
}
