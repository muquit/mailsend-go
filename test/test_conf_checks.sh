#!/bin/bash

########################################################################
# Test the -conf option: file validation and security checks.
# No SMTP server needed. Every case must fail BEFORE any connection.
# Run from the top directory:  MAILSEND=./mailsend-go test/test_conf_checks.sh
# Part of mailsend-go
########################################################################

MAILSEND="${MAILSEND:-./mailsend-go}"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

pass=0
fail=0

# expect_fail "name" "grep pattern in output" args...
# Output must match the pattern and must NOT contain the secret.
expect_fail() {
    local name=$1 pattern=$2
    shift 2
    local out rc
    out=$("$MAILSEND" "$@" 2>&1)
    rc=$?
    if [[ $rc -ne 0 ]] && grep -q -- "$pattern" <<<"$out" && ! grep -q "s3cretvalue" <<<"$out"; then
        echo "PASS: $name"
        ((pass++))
    else
        echo "FAIL: $name (rc=$rc, expected /$pattern/)"
        echo "$out" | sed 's/^/      /'
        ((fail++))
    fi
}

mk() { # mk file mode content
    printf '%b' "$3" >"$1"
    chmod "$2" "$1"
}

BASE=(-sub t body -msg hi)

mk "$TMP/secret644.yaml" 644 'smtp: localhost\nuser: u\npass: s3cretvalue\nf: a@example.com\nto: [b@example.com]\n'
expect_fail "0644 file with pass is refused" "chmod 600" -conf "$TMP/secret644.yaml" "${BASE[@]}"

mk "$TMP/token644.yaml" 640 'smtp: localhost\nuser: u\noauth2: true\ntoken: s3cretvalue\n'
expect_fail "0640 file with token is refused" "chmod 600" -conf "$TMP/token644.yaml" "${BASE[@]}"

mk "$TMP/unknown.yaml" 600 'smtp: localhost\nprot: 465\n'
expect_fail "unknown key is rejected and named" "unknown key 'prot'" -conf "$TMP/unknown.yaml" "${BASE[@]}"

mk "$TMP/type.yaml" 600 'smtp: localhost\nport: s3cretvalue\n'
expect_fail "wrong type: no value in error" "line 2" -conf "$TMP/type.yaml" "${BASE[@]}"

mk "$TMP/syntax.yaml" 600 'smtp: localhost\npass: [s3cretvalue\n'
expect_fail "syntax error: no value in error" "line" -conf "$TMP/syntax.yaml" "${BASE[@]}"

mk "$TMP/empty.yaml" 600 ''
expect_fail "empty file" "empty" -conf "$TMP/empty.yaml" "${BASE[@]}"

head -c 70000 /dev/zero | tr '\0' 'a' >"$TMP/big.yaml"
chmod 600 "$TMP/big.yaml"
expect_fail "oversized file" "too large" -conf "$TMP/big.yaml" "${BASE[@]}"

expect_fail "directory" "not a regular file" -conf "$TMP" "${BASE[@]}"
expect_fail "missing file" "cannot open" -conf "$TMP/nope.yaml" "${BASE[@]}"
expect_fail "missing value" "Missing value" -conf

mk "$TMP/both.yaml" 600 'smtp: localhost\nuser: u\npass: s3cretvalue\noauth2: true\n'
expect_fail "pass and oauth2 together" "cannot use both" -conf "$TMP/both.yaml" "${BASE[@]}"

mk "$TMP/nouser.yaml" 600 'smtp: localhost\nf: a@example.com\nto: [b@example.com]\npass: s3cretvalue\n'
expect_fail "pass without user" "no user" -conf "$TMP/nouser.yaml" "${BASE[@]}"

mk "$TMP/badprov.yaml" 600 'use: nosuchprovider\n'
expect_fail "unknown mail provider" "not known" -conf "$TMP/badprov.yaml" "${BASE[@]}"

# no secrets: permissive mode is fine, so this must get past the checks
# and fail later only because required options are missing
mk "$TMP/nosecret644.yaml" 644 'smtp: localhost\n'
expect_fail "0644 without secrets passes the check (fails on missing -f/-t)" "required" -conf "$TMP/nosecret644.yaml" "${BASE[@]}"

echo
echo "passed: $pass, failed: $fail"
[[ $fail -eq 0 ]]
