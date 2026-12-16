#!/usr/bin/env bash
# Log in to Xperc and save the access + refresh tokens next to this script. Run it yourself
# once after install, and again when /read-ticket says NO_TOKEN or REFRESH_EXPIRED. Your password is read locally (read -s) and never stored — only the
# resulting access token is written to the token file.
set -euo pipefail

BASE="https://api2.xperc.com"
TARGET_DOMAIN="xperc.xcorp.app"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOKEN_FILE="$DIR/.xperc-token"
REFRESH_FILE="$DIR/.xperc-refresh-token"

while [ -z "${EMAIL:-}" ]; do read -rp "Xperc email: " EMAIL; done
read -rsp "Xperc password: " PASSWORD; echo

# 1) BASIC login -> accountAccessToken + accountCompanies
login_res="$(curl -s -X POST "$BASE/auth/login" \
  -H 'Content-Type: application/json' \
  --data-binary @<(jq -nc --arg u "$EMAIL" --arg p "$PASSWORD" \
      '{user:$u, password:$p, authProvider:"BASIC"}'))"
unset PASSWORD

acc_token="$(printf '%s' "$login_res" | jq -r '.accountAccessToken // empty')"
[ -n "$acc_token" ] || { echo "Login failed: $login_res"; exit 1; }

# 2) pick the account-company whose company.domain == target
ac_id="$(printf '%s' "$login_res" | jq -r --arg d "$TARGET_DOMAIN" \
  'first(.accountCompanies[] | select(.company.domain==$d) | .id) // empty')"
[ -n "$ac_id" ] || { echo "No account-company for domain $TARGET_DOMAIN"; exit 1; }

# 3) company login -> the real accessToken (+ ~1-year refreshToken)
comp_res="$(curl -s -X POST "$BASE/account-companies/$ac_id/login" \
  -H "authorization: Bearer $acc_token")"
access="$(printf '%s' "$comp_res" | jq -r '.accessToken // empty')"
refresh="$(printf '%s' "$comp_res" | jq -r '.refreshToken // empty')"
[ -n "$access" ] || { echo "Company login failed: $comp_res"; exit 1; }

mkdir -p "$(dirname "$TOKEN_FILE")"
( umask 077; printf '%s' "$access" > "$TOKEN_FILE" )
[ -n "$refresh" ] && ( umask 077; printf '%s' "$refresh" > "$REFRESH_FILE" )
echo "OK — access token saved to $TOKEN_FILE"
[ -n "$refresh" ] && echo "OK — refresh token saved to $REFRESH_FILE"
