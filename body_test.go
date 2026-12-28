package main

import "testing"

func TestEmptyMessageBeforeAttachment(t *testing.T) {
	previous := mailsend.body
	defer func() { mailsend.body = previous }()

	args := []string{"body", "-msg", "", "attach", "-file", "file.txt"}
	last := parseBodyCommandParams(args, "body")
	if last != 2 {
		t.Fatalf("last body argument = %d, want 2", last)
	}
	if mailsend.body.content != "" || mailsend.body.mimeType != "text/plain" {
		t.Errorf("unexpected empty message body: %+v", mailsend.body)
	}
}
