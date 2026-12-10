# Configuration File

**Introduced in v1.0.15, Not released it, code checked in (Dec-09-2026)**

The option `-conf file` loads connection, authentication and sender/recipient
settings from a YAML file. It is useful for tools that invoke `mailsend-go`
(monitoring tools, cron jobs, etc.), because the command stays short and
`-pass` and `-token` do not appear in `ps` output, shell history or logs.

The file is only read when `-conf` is given. Without it, nothing changes.

```bash
mailsend-go -conf ~/.config/mailsend-go.yaml -sub "Disk full" \
    body -msg "/var is 98% full"
```

To keep the password out of the file, set it with an environment variable
(`SMTP_USER_PASS` or `SMTP_OAUTH_TOKEN`) before running `mailsend-go`:

```bash
 export SMTP_USER_PASS='your password'
```

> [!TIP]
> If your shell has `HISTCONTROL=ignorespace` set (the default in many
> bash setups), type a single leading space before the `export` command to
> keep the password out of your shell history. In zsh, the same is done with
> `setopt HIST_IGNORE_SPACE`.

## File Format

YAML, flat key/value pairs. Key names match the command line flags. JSON is
not supported.

```yaml
# mailsend-go.yaml
smtp: smtp.example.com
port: 465
ssl: true
domain: myhost.example.com
verifyCert: true

user: alerts@example.com
# pass: better to leave this out and use the SMTP_USER_PASS env variable

f: alerts@example.com
fname: Monitoring
to:
  - ops@example.com
  - oncall@example.com
```

STARTTLS is the default. Set `ssl: true` for SSL/TLS (same as `-ssl`).
For OAuth2, set `oauth2: true` and supply the token with `SMTP_OAUTH_TOKEN`
(or `token` in the file).

### Supported Keys

| Key          | Same as flag   | Type            | Description                                        |
|--------------|----------------|-----------------|----------------------------------------------------|
| `smtp`       | `-smtp`        | string          | SMTP server host name or IP address                |
| `use`        | `-use`         | string          | Well known provider: gmail, yahoo, outlook, gmx, zoho, aol. Sets server, port and ssl |
| `port`       | `-port`        | integer         | SMTP server port. Default is 587                   |
| `domain`     | `-domain`      | string          | Domain name for SMTP HELO. Default is localhost    |
| `ssl`        | `-ssl`         | boolean         | SMTP over SSL/TLS. Default is STARTTLS             |
| `verifyCert` | `-verifyCert`  | boolean         | Verify the server certificate. Default is no       |
| `user`       | `auth -user`   | string          | Username for authentication (the email address for OAuth2) |
| `pass`       | `auth -pass`   | string          | Password for basic authentication. Prefer `SMTP_USER_PASS` |
| `oauth2`     | `auth -oauth2` | boolean         | Use OAuth2 (XOAUTH2) instead of a password         |
| `token`      | `auth -token`  | string          | OAuth2 access token. Prefer `SMTP_OAUTH_TOKEN`     |
| `f`          | `-f`           | string          | Sender email address                               |
| `fname`      | `-fname`       | string          | Sender name                                        |
| `to`         | `-t`           | list of strings | Recipient addresses                                |
| `cc`         | `-cc`          | list of strings | Carbon copy addresses                              |
| `bcc`        | `-bcc`         | list of strings | Blind carbon copy addresses                        |
| `rt`         | `-rt`          | string          | Reply-to address                                   |
| `cs`         | `-cs`          | string          | Character set for text/HTML. Default is utf-8      |

Unknown keys are an error (catches typos such as `prot: 465`). Per-message
options (`-sub`, `body`, `attach`, `header`) and `-list`, `-log`, `-q`,
`-info`, `-printCerts` are not supported in the file. The file is limited
to 64 KB and must be a regular file. `${VAR}` and `~` are not expanded.

### Precedence

Highest to lowest:

1. Command line flags
2. Environment variables (`SMTP_USER_PASS`, `SMTP_OAUTH_TOKEN`)
3. Configuration file

A flag for `to`, `cc` or `bcc` **replaces** the file's list, it does not
append. If an `auth` command is given on the command line, it replaces the
file's authentication settings.

`ssl`, `verifyCert` and `oauth2` have no negated form, so a flag can turn them
on but never off. If a setting must vary between runs, leave it out of the
file and pass the flag when needed.

## Security

### Threat model

The file (like an environment variable or a command line option) protects
against:

* other local users reading the credentials (file permissions, ownership)
* accidental exposure in `ps` output, shell history and logs
* misconfiguration, such as a file left world-readable

It does **not** protect against anyone who already has access to your
account. Such a person can read the file, read the process environment, or
simply run `mailsend-go` with the same configuration. For the same reason,
obfuscating or encrypting values in the file is not supported: the key would
have to be stored where the program can reach it, so it only moves the secret.

### Credentials in the file

The file is plaintext. It is better to keep non-secret settings in the file
and supply the password with `SMTP_USER_PASS` (or `SMTP_OAUTH_TOKEN`) from
your secret store. `pass` and `token` are allowed in the file, but not
recommended.

### Permission and ownership check (Unix)

If the file contains `pass` or `token`, `mailsend-go` refuses to run when:

* the file is accessible by group or others. Run `chmod 600 file.yaml`
* the file is owned by someone other than the current user or root

Both checks are done on the opened file, not the path. If the file has no
secrets, they are skipped.

On Windows no permission or ownership check is done. Use NTFS ACLs to
restrict the file to your user.

### Error messages

Errors report only the line number (and the key name for an unknown key),
never the value, because a value may be a password.

### TLS

A file can only turn `ssl` and `verifyCert` on, it cannot weaken what the
command line asked for.
