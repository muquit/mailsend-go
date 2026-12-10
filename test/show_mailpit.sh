#!/bin/bash

########################################################################
# Print the messages stored in Mailpit using its API (no web UI needed).
# Usage:
#   test/show_mailpit.sh            list messages (subject, from, to)
#   test/show_mailpit.sh -v         also show the message text
#   test/show_mailpit.sh -d         delete all messages
# Environment: MAILPIT_API (default http://127.0.0.1:8025)
# Part of mailsend-go
########################################################################

API="${MAILPIT_API:-http://127.0.0.1:8025}/api/v1"

command -v curl >/dev/null || { echo "ERROR: curl not found"; exit 1; }
command -v python3 >/dev/null || { echo "ERROR: python3 not found"; exit 1; }

case "$1" in
-d)
    curl -s -f -m 10 -X DELETE "$API/messages" >/dev/null \
        || { echo "ERROR: cannot reach Mailpit at $API"; exit 1; }
    echo "Deleted all messages"
    exit 0
    ;;
-v) VERBOSE=1 ;;
"") VERBOSE=0 ;;
*)
    echo "Usage: $0 [-v | -d]"
    exit 1
    ;;
esac

LIST=$(curl -s -f -m 10 "$API/messages") \
    || { echo "ERROR: cannot reach Mailpit at $API. Is test/start_mailpit.sh running?"; exit 1; }

# $API and the list are passed as arguments / stdin, not interpolated into code
printf '%s' "$LIST" | python3 -I -c '
import json, sys, urllib.request
api, verbose = sys.argv[1], sys.argv[2] == "1"
data = json.load(sys.stdin)
msgs = data.get("messages", [])
print("%d message(s)\n" % len(msgs))
# the API lists newest first; show oldest first
for n, m in enumerate(reversed(msgs), 1):
    to = ", ".join(t["Address"] for t in m["To"])
    print("%d. %s" % (n, m["Subject"]))
    print("   From: %s <%s>" % (m["From"]["Name"], m["From"]["Address"]))
    print("   To:   %s" % to)
    if m.get("Cc"):
        print("   Cc:   %s" % ", ".join(t["Address"] for t in m["Cc"]))
    print("   Auth: %s" % (m.get("Username") or "(none)"))
    if verbose:
        with urllib.request.urlopen("%s/message/%s" % (api, m["ID"]), timeout=10) as r:
            body = json.load(r)
        print("   Text: %s" % (body.get("Text") or "").strip().replace("\n", "\n         "))
    print()
' "$API" "$VERBOSE"
