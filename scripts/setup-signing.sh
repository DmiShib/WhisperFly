#!/usr/bin/env bash
# scripts/setup-signing.sh
#
# One-time setup: creates a free, self-signed code-signing certificate
# ("WhisperFly Local Signing") in your login keychain.
#
# Why: without a certificate every build is signed ad-hoc, and macOS ties
# Accessibility / Microphone permissions to that exact build. Each rebuild then
# loses them. A build signed with this certificate has a designated requirement
# of "bundle id + this certificate", which stays the same across rebuilds, so
# permissions are granted once and kept.
#
# Privacy: the certificate and its private key live only in your login
# keychain. Nothing is written to the repository; temp files are deleted.
# No Apple account, no password prompt. The certificate is not marked as
# trusted, so it cannot be used to vouch for anything else.
#
# Usage:
#   ./scripts/setup-signing.sh
#
# Undo:
#   security delete-identity -c "WhisperFly Local Signing"

set -euo pipefail

IDENTITY="WhisperFly Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
# Apple's LibreSSL writes a PKCS#12 that `security import` accepts; a newer
# Homebrew OpenSSL first in PATH would need extra legacy flags.
OPENSSL=/usr/bin/openssl

if security find-identity -p codesigning 2>/dev/null | grep -q "\"$IDENTITY\""; then
    echo "==> \"$IDENTITY\" already exists — nothing to do."
    exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/cert.cnf" <<EOF
[req]
distinguished_name = dn
prompt = no
x509_extensions = ext
[dn]
CN = $IDENTITY
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF

echo "==> Creating certificate \"$IDENTITY\" (valid 10 years)..."
"$OPENSSL" req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -config "$WORK/cert.cnf" -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null

# A random one-off password only protects the temp .p12 file.
P12_PASS="$("$OPENSSL" rand -hex 16)"
"$OPENSSL" pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -out "$WORK/identity.p12" -passout "pass:$P12_PASS"

echo "==> Importing into the login keychain (codesign may use the key)..."
security import "$WORK/identity.p12" -k "$KEYCHAIN" -P "$P12_PASS" -T /usr/bin/codesign >/dev/null

echo "==> Done. Builds from scripts/build-app.sh are now signed with \"$IDENTITY\"."
echo "    The first signing may ask for keychain access — choose \"Always Allow\"."
