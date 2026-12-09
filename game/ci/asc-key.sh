#!/usr/bin/env bash
# Portable to the macOS runner (perl, not GNU sed). Rebuilds the App Store Connect API key from the ASC_KEY_P8 secret into a .p8 file and checks it, printing only
# shape diagnostics (never key material). Accepts the secret as pasted from the file, with CRLF line ends, with
# literal "\n" sequences, collapsed onto one line, base64 of the whole file, or the bare base64 body.
#   game/ci/asc-key.sh OUT_FILE      (reads ASC_KEY_P8 from the environment)
set -euo pipefail
OUT=$1
: "${ASC_KEY_P8:?ASC_KEY_P8 is empty}"
umask 077
raw=$(mktemp); body=$(mktemp); trap 'rm -f "$raw" "$body"' EXIT
printf '%s' "$ASC_KEY_P8" > "$raw"

diag() { # shape only
  local f=$1
  echo "  bytes=$(wc -c < "$f" | tr -d ' ') lines=$(awk 'END{print NR}' "$f")" \
       "begin=$(grep -c -- '-----BEGIN PRIVATE KEY-----' "$f" || true)" \
       "end=$(grep -c -- '-----END PRIVATE KEY-----' "$f" || true)" \
       "cr=$(tr -cd '\r' < "$f" | wc -c | tr -d ' ')" \
       "literal_backslash_n=$(grep -c '\\n' "$f" || true)"
}
echo "Secret as stored:"; diag "$raw"

# 1. Strip CR and turn literal \n into newlines.
perl -pe 's/\r//g; s/\\n/\n/g' "$raw" > "$body.tmp" && mv "$body.tmp" "$raw"
# 2. If there is no PEM header, the secret may be base64 of the whole file.
if ! grep -q -- '-----BEGIN' "$raw"; then
  if tr -d ' \n\t' < "$raw" | base64 -d > "$body.dec" 2>/dev/null && grep -q -- '-----BEGIN' "$body.dec"; then
    echo "Secret was base64 of the whole .p8 file; decoded."; mv "$body.dec" "$raw"
    perl -pi -e 's/\r//g' "$raw"
  else
    rm -f "$body.dec"; echo "Secret has no PEM header; treating it as the bare key body."
  fi
fi
# 3. Rebuild a clean PEM: header, body re-wrapped at 64 columns, footer.
perl -0pe 's/-----(BEGIN|END) [A-Z ]*-----//g; s/\s+//g' "$raw" > "$body"
{ echo '-----BEGIN PRIVATE KEY-----'; fold -w 64 "$body"; echo; echo '-----END PRIVATE KEY-----'; } | sed '/^$/d' > "$OUT"
chmod 600 "$OUT"
echo "Rebuilt key file:"; diag "$OUT"
echo "  body_base64_chars=$(wc -c < "$body" | tr -d ' ') (an App Store Connect EC P-256 key is about 200)"

# 4. Parse it. Pass/fail only.
if openssl pkey -in "$OUT" -noout 2>/dev/null; then
  echo "Key parses: yes"
else
  echo "::error::ASC_KEY_P8 does not contain a readable private key even after cleanup. Re-create the secret (game/SHIPPING.md)."
  exit 1
fi
