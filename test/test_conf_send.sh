#!/bin/bash

########################################################################
# Test the -conf option by sending mail to Mailpit. See
# test_starttls_success.sh for how to start Mailpit.
# Mailpit MUST offer STARTTLS and require a login, because mailsend-go
# refuses to log in over an unencrypted connection. For example:
#   openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem \
#       -days 30 -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost"
#   echo "test:test" > auth.txt
#   mailpit --smtp-tls-cert cert.pem --smtp-tls-key key.pem --smtp-auth-file auth.txt
# Run from the top directory:  test/test_conf_send.sh
# Check the Mailpit web UI (http://127.0.0.1:8025) for the messages:
#   1. "conf: file only"
#   2. "conf: flag overrides file"        (file port is wrong)
#   3. "conf: env overrides file pass"    (file pass is wrong)
#   4. "conf: auth command overrides file user/pass"
# Part of mailsend-go
########################################################################

MAILSEND="${MAILSEND:-./mailsend-go}"
MAILPIT_HOST="${MAILPIT_HOST:-localhost}"
MAILPIT_PORT="${MAILPIT_PORT:-1025}"
MAILPIT_USER="${MAILPIT_USER:-test}"
MAILPIT_PASS="${MAILPIT_PASS:-test}"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
unset SMTP_USER_PASS SMTP_OAUTH_TOKEN

pass=0
fail=0

check() { # check name expected_rc cmd...
    local name=$1 want=$2
    shift 2
    local out rc
    out=$("$@" 2>&1)
    rc=$?
    if [[ ($want == ok && $rc -eq 0) || ($want == fail && $rc -ne 0) ]]; then
        echo "PASS: $name"
        ((pass++))
    else
        echo "FAIL: $name (rc=$rc, wanted $want)"
        echo "$out" | sed 's/^/      /'
        ((fail++))
    fi
}

conf="$TMP/c.yaml"
cat >"$conf" <<YAML
smtp: $MAILPIT_HOST
port: $MAILPIT_PORT
user: $MAILPIT_USER
f: sender@example.com
fname: Conf Test
to:
  - test@example.com
YAML
chmod 600 "$conf"

# 1. everything from the file, password from env
export SMTP_USER_PASS="$MAILPIT_PASS"
check "file only" ok "$MAILSEND" -conf "$conf" -sub "conf: file only" body -msg "from -conf"

# 2. wrong port in file, flag fixes it
sed 's/^port:.*/port: 1/' "$conf" >"$TMP/badport.yaml"; chmod 600 "$TMP/badport.yaml"
check "file port is wrong, must fail" fail "$MAILSEND" -conf "$TMP/badport.yaml" -sub x body -msg x
check "flag overrides file" ok "$MAILSEND" -conf "$TMP/badport.yaml" -port "$MAILPIT_PORT" \
    -sub "conf: flag overrides file" body -msg "flag wins"

# 3. wrong pass in file (0600), env must win
cat "$conf" >"$TMP/envpass.yaml"; echo "pass: wrongpassword" >>"$TMP/envpass.yaml"
chmod 600 "$TMP/envpass.yaml"
check "env overrides file pass" ok "$MAILSEND" -conf "$TMP/envpass.yaml" \
    -sub "conf: env overrides file pass" body -msg "env wins"
SMTP_USER_PASS=wrongpassword check "wrong password must fail" fail \
    "$MAILSEND" -conf "$conf" -sub x body -msg x

# 4. auth command on the command line replaces the file's auth
check "auth command overrides file" ok "$MAILSEND" -conf "$conf" \
    -sub "conf: auth command overrides file user/pass" \
    auth -user "$MAILPIT_USER" -pass "$MAILPIT_PASS" body -msg "auth cmd wins"

# 5. -t flag replaces the file's list
check "-t replaces file recipients" ok "$MAILSEND" -conf "$conf" -t other@example.com \
    -sub "conf: -t replaces" body -msg "only other@example.com"

echo
echo "passed: $pass, failed: $fail (also check the Mailpit UI)"
[[ $fail -eq 0 ]]
