#!/bin/bash

########################################################################
# Start Mailpit for testing mailsend-go (STARTTLS + login required).
# Creates a self-signed certificate and a login file (test:test) in a
# temporary directory, runs Mailpit in the foreground, and removes the
# directory when Mailpit stops (Ctrl-C).
# SMTP: 127.0.0.1:1025   Web UI: http://127.0.0.1:8025
# Login: test / test
# Then, in another terminal, from the top directory:
#   test/test_conf_send.sh
# Part of mailsend-go
########################################################################

for cmd in mailpit openssl; do
    command -v "$cmd" >/dev/null || { echo "ERROR: $cmd not found in PATH"; exit 1; }
done

TMPDIR_MP=$(mktemp -d) || exit 1
cleanup() {
    rm -rf "$TMPDIR_MP"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

cd "$TMPDIR_MP" || exit 1
openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem \
    -days 7 -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost" \
    >/dev/null 2>&1 || { echo "ERROR: openssl failed to create the certificate"; exit 1; }
echo "test:test" >auth.txt

echo "Starting Mailpit with STARTTLS and login test/test"
echo "SMTP: 127.0.0.1:1025   Web UI: http://127.0.0.1:8025"
echo "Temporary files in $TMPDIR_MP (removed when Mailpit stops). Ctrl-C to stop."
echo ""

mailpit --smtp-tls-cert cert.pem --smtp-tls-key key.pem --smtp-auth-file auth.txt \
    --listen 127.0.0.1:8025 --smtp 127.0.0.1:1025
