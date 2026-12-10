#!/bin/bash

########################################################################
# Send a real mail through smtp.gmail.com using -conf.
# Prompts for the sender (Gmail address that logs in, From), the recipient (To)
# and the sender's app password, writes them to a
# temporary 0600 conf file, and always removes it on exit (normal end,
# error, Ctrl-C, kill). The password is never put on the command line.
# Usage (from the top directory):
#   test/test_conf_gmail.sh
# Optional environment variables, to skip prompts:
#   GMAIL_USER, GMAIL_TO (default: GMAIL_USER), GMAIL_PORT (default 587),
#   MAILSEND (default ./mailsend-go)
# Port 465 enables SSL/TLS, anything else uses STARTTLS.
# Part of mailsend-go
########################################################################

MAILSEND="${MAILSEND:-./mailsend-go}"
PORT="${GMAIL_PORT:-587}"

umask 077
TMPDIR_CONF=$(mktemp -d) || exit 1
# read -s turns off terminal echo. Restore the saved settings on any exit,
# otherwise Ctrl-C at the password prompt leaves the terminal without echo.
STTY_SAVED=""
if [[ -t 0 ]]; then
    STTY_SAVED=$(stty -g 2>/dev/null)
fi
cleanup() {
    [[ -n $STTY_SAVED ]] && stty "$STTY_SAVED" 2>/dev/null
    rm -rf "$TMPDIR_CONF"
}
trap cleanup EXIT
trap 'echo; exit 130' INT
trap 'exit 143' TERM HUP

CONF="$TMPDIR_CONF/gmail.yaml"

cat <<BANNER
=======================================================================
 This test will create a temporary file containing your Gmail
 credentials (address and password) for use with mailsend-go -conf:

   $CONF

 The file is readable only by you (mode 600) and will be removed
 automatically when the test is over, including on error or Ctrl-C.
=======================================================================

BANNER

USER_ADDR="${GMAIL_USER:-}"
if [[ -z $USER_ADDR ]]; then
    read -r -p "Sender (From) Gmail address: " USER_ADDR
fi
read -r -s -p "Password for $USER_ADDR (Gmail app password, hidden): " PASSWORD
echo
TO_ADDR="${GMAIL_TO:-}"
if [[ -z $TO_ADDR ]]; then
    read -r -p "Recipient (To) address [${USER_ADDR}]: " TO_ADDR
    TO_ADDR="${TO_ADDR:-$USER_ADDR}"
fi
if [[ -z $USER_ADDR || -z $PASSWORD ]]; then
    echo "ERROR: address and password are required"
    exit 1
fi

{
    echo "smtp: smtp.gmail.com"
    echo "port: $PORT"
    [[ $PORT == 465 ]] && echo "ssl: true"
    echo "verifyCert: true"
    echo "user: '${USER_ADDR//\'/\'\'}'"
    echo "pass: '${PASSWORD//\'/\'\'}'"
    echo "f: '${USER_ADDR//\'/\'\'}'"
    echo "fname: mailsend-go test"
    echo "to: ['${TO_ADDR//\'/\'\'}']"
} >"$CONF"
chmod 600 "$CONF"
unset PASSWORD
# a stale value in the environment would override the file's pass
unset SMTP_USER_PASS SMTP_OAUTH_TOKEN

echo "=== -conf test against Gmail ==="
echo "Temporary conf file: $CONF (removed on exit)"
echo "To: $TO_ADDR, port: $PORT"
echo ""

output=$("$MAILSEND" -conf "$CONF" \
    -sub "mailsend-go -conf test $(date '+%Y-%m-%d %H:%M:%S')" \
    body -msg "This message was sent using mailsend-go -conf with a temporary conf file." 2>&1)
rc=$?
echo "$output"
echo ""

if [[ $rc -eq 0 ]]; then
    echo "PASS: mail sent (exit $rc). Check the inbox of $TO_ADDR."
else
    echo "FAIL: mailsend-go exit $rc."
fi
# cleanup runs via the EXIT trap
exit $((rc != 0))
