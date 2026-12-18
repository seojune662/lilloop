#!/bin/zsh
# Makes, once, a signing identity that exists only on this Mac.
#
# An app signed ad hoc is identified by the hash of that one build, so macOS
# drops its screen recording and accessibility decisions on every rebuild.
# An app signed with a certificate is identified by that certificate, and
# the decisions last for as long as the certificate is the same.
#
# The certificate and its key go into a keychain of their own, in one folder
# outside the project. That keychain is added to this user's keychain search
# list, because codesign only finds an identity there. The login keychain is
# not written to, and no certificate trust setting is changed.
#
#   ./Scripts/local-signing.sh            create it if it is not there
#   ./Scripts/local-signing.sh --path     print the folder
#   ./Scripts/local-signing.sh --remove   take it off the search list and delete it;
#                                         the next build is signed ad hoc again
set -euo pipefail
name="LIL LOOP Local Signing"
home="$HOME/Library/Application Support/LilLoopSigning"
keychain="$home/lilloop-signing.keychain-db"
secret="$home/password"

# The user's search list, one path a line.
listed() { security list-keychains -d user | sed -E 's/^[[:space:]]*"(.*)"$/\1/' }

case "${1:-}" in
--path)
    echo "$home"
    exit 0
    ;;
--remove)
    others=("${(@f)$(listed | grep -vxF "$keychain" || true)}")
    security list-keychains -d user -s ${others:#}
    [[ -e "$keychain" ]] && security delete-keychain "$keychain"
    rm -f "$secret" "$home"/.fl*(N)
    [[ -d "$home" ]] && rmdir "$home"
    echo "Removed \"$name\""
    exit 0
    ;;
esac
if [[ -e "$keychain" && -e "$secret" ]]; then
    echo "The local signing identity is already there: $home"
    exit 0
fi
if [[ -e "$keychain" || -e "$secret" ]]; then
    echo "Half of a signing identity is in $home. Run this with --remove, then again." >&2
    exit 1
fi
mkdir -p "$home"
chmod 700 "$home"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cat > "$work/request.cnf" <<EOF
[ req ]
distinguished_name = subject
x509_extensions = usage
prompt = no
[ subject ]
CN = $name
[ usage ]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$work/request.cnf" \
    -keyout "$work/key.pem" -out "$work/certificate.pem" 2>/dev/null
# The password only keeps the keychain from standing open on disk. It is
# kept beside it so that a build can unlock it without asking anybody.
umask 077
/usr/bin/openssl rand -hex 24 > "$secret"
password="$(<"$secret")"
/usr/bin/openssl pkcs12 -export -inkey "$work/key.pem" -in "$work/certificate.pem" -name "$name" \
    -out "$work/identity.p12" -passout "pass:$password"
security create-keychain -p "$password" "$keychain"
# No lock after a while or on sleep: a build unlocks it when it needs it.
security set-keychain-settings "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$work/identity.p12" -k "$keychain" -P "$password" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" >/dev/null
current=("${(@f)$(listed)}")
if (( ! ${current[(Ie)$keychain]} )); then
    security list-keychains -d user -s ${current:#} "$keychain"
fi
echo "Created \"$name\" in $home"
