package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func writeConf(t *testing.T, content string, mode os.FileMode) string {
	t.Helper()
	p := filepath.Join(t.TempDir(), "c.yaml")
	if err := os.WriteFile(p, []byte(content), mode); err != nil {
		t.Fatal(err)
	}
	return p
}

func TestLoadConfOK(t *testing.T) {
	p := writeConf(t, "smtp: s.example.com\nport: 465\nssl: true\nto:\n  - a@x.com\n  - b@x.com\n", 0644)
	c, err := loadConf(p)
	if err != nil {
		t.Fatal(err)
	}
	if c.SMTP != "s.example.com" || c.Port != 465 || !c.SSL || len(c.To) != 2 {
		t.Fatalf("bad parse: %+v", c)
	}
}

func TestPermissionCheck(t *testing.T) {
	if os.Getenv("OS") == "Windows_NT" {
		t.Skip()
	}
	if _, err := loadConf(writeConf(t, "pass: s3cret\n", 0644)); err == nil || !strings.Contains(err.Error(), "chmod 600") {
		t.Fatalf("0644 with pass must fail: %v", err)
	}
	if _, err := loadConf(writeConf(t, "pass: s3cret\n", 0600)); err != nil {
		t.Fatalf("0600 must pass: %v", err)
	}
	if _, err := loadConf(writeConf(t, "smtp: x\n", 0644)); err != nil {
		t.Fatalf("0644 without secrets must pass: %v", err)
	}
}

func TestBadInputs(t *testing.T) {
	dir := t.TempDir()
	cases := map[string]string{
		"unknown":  "prot: 465\n",
		"wrongtyp": "port: hunter2\n",
		"empty":    "",
		"big":      "smtp: " + strings.Repeat("a", maxConfSize+10) + "\n",
	}
	for name, content := range cases {
		_, err := loadConf(writeConf(t, content, 0600))
		if err == nil {
			t.Errorf("%s: expected error", name)
		} else if strings.Contains(err.Error(), "hunter2") {
			t.Errorf("%s: error leaks value: %v", name, err)
		}
	}
	if _, err := loadConf(dir); err == nil {
		t.Error("directory must fail")
	}
	if _, err := loadConf(filepath.Join(dir, "missing.yaml")); err == nil {
		t.Error("missing file must fail")
	}
}

func TestSecretNotInError(t *testing.T) {
	_, err := loadConf(writeConf(t, "pass: [unclosed s3cret\n", 0600))
	if err == nil || strings.Contains(err.Error(), "s3cret") {
		t.Fatalf("bad: %v", err)
	}
}

func TestApplyConfAndAuth(t *testing.T) {
	mailsend = Mailsend{}
	confAuth = nil
	t.Setenv("SMTP_USER_PASS", "envpass")
	c := &confFile{SMTP: "s", Port: 465, SSL: true, User: "u", Pass: "filepass", To: []string{"a@x", "b@x"}}
	if err := applyConf(c); err != nil {
		t.Fatal(err)
	}
	o := mailsend.options
	if o.SMTPServer != "s" || o.Port != 465 || !o.Ssl || o.To != "a@x,b@x" {
		t.Fatalf("options: %+v", o)
	}
	if err := resolveConfAuth(); err != nil {
		t.Fatal(err)
	}
	if mailsend.auth.Password != "envpass" {
		t.Fatalf("env must override file, got %q", mailsend.auth.Password)
	}
}

func TestConfOAuth2(t *testing.T) {
	mailsend = Mailsend{}
	confAuth = nil
	os.Unsetenv("SMTP_OAUTH_TOKEN")
	if err := applyConf(&confFile{User: "u", OAuth2: true, Token: "tok"}); err != nil {
		t.Fatal(err)
	}
	if err := resolveConfAuth(); err != nil {
		t.Fatal(err)
	}
	if !mailsend.auth.OAuth2 || mailsend.auth.Token != "tok" {
		t.Fatalf("auth: %+v", mailsend.auth)
	}
}
