package main

// Support for the -conf file option (GitHub Issue #77).
// See docs/conf.md for the design.

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"os"
	"regexp"
	"strings"

	"go.yaml.in/yaml/v3"
)

const maxConfSize = 64 * 1024

// confFile mirrors the command line flag names. Unknown keys are an error.
type confFile struct {
	SMTP       string   `yaml:"smtp"`
	Use        string   `yaml:"use"`
	Port       int      `yaml:"port"`
	Domain     string   `yaml:"domain"`
	SSL        bool     `yaml:"ssl"`
	VerifyCert bool     `yaml:"verifyCert"`
	User       string   `yaml:"user"`
	Pass       string   `yaml:"pass"`
	OAuth2     bool     `yaml:"oauth2"`
	Token      string   `yaml:"token"`
	From       string   `yaml:"f"`
	FromName   string   `yaml:"fname"`
	To         []string `yaml:"to"`
	Cc         []string `yaml:"cc"`
	Bcc        []string `yaml:"bcc"`
	ReplyTo    string   `yaml:"rt"`
	CharSet    string   `yaml:"cs"`
}

func (c *confFile) hasSecrets() bool {
	return c.Pass != "" || c.Token != ""
}

var (
	reLine    = regexp.MustCompile(`line (\d+)`)
	reUnknown = regexp.MustCompile(`line (\d+): field (\S+) not found`)
)

// sanitizeYAMLError reports only a line number (and the key name for an
// unknown key). YAML errors can echo source text, which may be a password.
func sanitizeYAMLError(path string, err error) error {
	msg := err.Error()
	if m := reUnknown.FindStringSubmatch(msg); m != nil {
		return fmt.Errorf("config file %s: unknown key '%s' at line %s", path, m[2], m[1])
	}
	if m := reLine.FindStringSubmatch(msg); m != nil {
		return fmt.Errorf("config file %s: invalid syntax or value type at line %s", path, m[1])
	}
	return fmt.Errorf("config file %s: invalid syntax or value type", path)
}

// loadConf opens, checks and parses the config file.
func loadConf(path string) (*confFile, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, fmt.Errorf("cannot open config file %s", path)
	}
	defer f.Close()

	// checks are done on the open handle, not the path (no check/use race)
	fi, err := f.Stat()
	if err != nil {
		return nil, fmt.Errorf("cannot stat config file %s", path)
	}
	if !fi.Mode().IsRegular() {
		return nil, fmt.Errorf("config file %s is not a regular file", path)
	}
	if fi.Size() > maxConfSize {
		return nil, fmt.Errorf("config file %s is too large (max %d bytes)", path, maxConfSize)
	}
	data, err := io.ReadAll(io.LimitReader(f, maxConfSize+1))
	if err != nil {
		return nil, fmt.Errorf("cannot read config file %s", path)
	}
	if len(data) > maxConfSize {
		return nil, fmt.Errorf("config file %s is too large (max %d bytes)", path, maxConfSize)
	}

	dec := yaml.NewDecoder(bytes.NewReader(data))
	dec.KnownFields(true)
	c := &confFile{}
	if err := dec.Decode(c); err != nil {
		if errors.Is(err, io.EOF) {
			return nil, fmt.Errorf("config file %s is empty", path)
		}
		return nil, sanitizeYAMLError(path, err)
	}

	if c.hasSecrets() {
		if err := checkConfSecurity(path, fi); err != nil {
			return nil, err
		}
	}
	if c.OAuth2 && c.Pass != "" {
		return nil, fmt.Errorf("config file %s: cannot use both pass and oauth2/token", path)
	}
	return c, nil
}

// applyProvider sets server/port/ssl for a -use provider name.
func applyProvider(name string) error {
	o := &mailsend.options
	switch name {
	case "gmail":
		o.SMTPServer, o.Port = "smtp.gmail.com", 587
	case "yahoo":
		o.SMTPServer, o.Port, o.Ssl = "smtp.mail.yahoo.com", 465, true
	case "outlook":
		o.SMTPServer, o.Port = "smtp.live.com", 587
	case "gmx":
		o.SMTPServer, o.Port, o.Ssl = "smtp.gmx.com", 465, true
	case "zoho":
		o.SMTPServer, o.Port, o.Ssl = "smtp.zoho.com", 465, true
	case "aol":
		o.SMTPServer, o.Port = "smtp.aol.com", 587
	default:
		return fmt.Errorf("Mailprovider '%s' not known", name)
	}
	return nil
}

func joinList(l []string) string {
	var out []string
	for _, s := range l {
		if s = strings.TrimSpace(s); s != "" {
			out = append(out, s)
		}
	}
	return strings.Join(out, ",")
}

// confAuth holds auth settings from the file; resolved after flag parsing
// only if no "auth" command was given on the command line.
var confAuth *confFile

// applyConf puts the file values into the options. It runs before the
// command line is parsed, so any flag overrides the file.
func applyConf(c *confFile) error {
	o := &mailsend.options
	if c.Use != "" {
		if err := applyProvider(c.Use); err != nil {
			return err
		}
	}
	if c.SMTP != "" {
		o.SMTPServer = c.SMTP
	}
	if c.Port != 0 {
		o.Port = c.Port
	}
	if c.Domain != "" {
		o.Domain = c.Domain
	}
	if c.SSL {
		o.Ssl = true
	}
	if c.VerifyCert {
		o.VerifyCert = true
	}
	o.From = c.From
	o.FromName = c.FromName
	o.To = joinList(c.To)
	o.Cc = joinList(c.Cc)
	o.Bcc = joinList(c.Bcc)
	o.ReplyToAddress = c.ReplyTo
	o.CharacterSet = c.CharSet
	if c.User != "" || c.Pass != "" || c.Token != "" || c.OAuth2 {
		confAuth = c
	}
	return nil
}

// resolveConfAuth builds mailsend.auth from the file. Env variables
// override pass/token from the file.
func resolveConfAuth() error {
	c := confAuth
	if c == nil {
		return nil
	}
	if c.User == "" {
		return errors.New("config file has pass/token/oauth2 but no user")
	}
	a := Auth{Username: c.User, OAuth2: c.OAuth2}
	if c.OAuth2 {
		a.Token = c.Token
		if v, ok := os.LookupEnv("SMTP_OAUTH_TOKEN"); ok {
			a.Token = v
		}
		if a.Token == "" {
			return errors.New("no OAuth2 token in config file or env variable SMTP_OAUTH_TOKEN")
		}
	} else {
		a.Password = c.Pass
		if v, ok := os.LookupEnv("SMTP_USER_PASS"); ok {
			a.Password = v
		}
		if a.Password == "" {
			return errors.New("no password in config file or env variable SMTP_USER_PASS")
		}
	}
	mailsend.auth = a
	return nil
}

// findConfArg returns the value of -conf/--conf, if given.
func findConfArg(args []string) (string, bool) {
	for i := 0; i < len(args); i++ {
		if args[i] == "-conf" || args[i] == "--conf" {
			if i+1 == len(args) {
				fatalError("Missing value for %s\n", args[i])
			}
			return args[i+1], true
		}
	}
	return "", false
}
