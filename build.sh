#!/usr/bin/env bash
# Builds dist/Unfurl.apk: the reading pages (web/), then the app around them.
#   DEBUG=1      builds dist/Unfurl-debug.apk instead, whose pages can be
#                inspected at chrome://inspect.
#   KOODO_DIR    where the Koodo Reader files come from (default: koodo/ in
#                this project; a full Koodo Reader checkout also works).
#                See NOTICE.md.
# build.ps1 does the same on Windows.
set -euo pipefail
cd "$(dirname "$0")"

for tool in node npm flutter java keytool; do
    command -v "$tool" > /dev/null || { echo "Missing tool: $tool" >&2; exit 1; }
done

(
    cd web
    if [[ ! -e node_modules/.package-lock.json || package-lock.json -nt node_modules/.package-lock.json ]]; then
        npm ci --no-fund --no-audit
    fi
    npm run build
)
test -s web/dist/reader.html
mkdir -p dist

if [[ "${DEBUG:-}" == 1 ]]; then
    flutter build apk --debug
    cp build/app/outputs/flutter-apk/app-debug.apk dist/Unfurl-debug.apk
    echo "Built dist/Unfurl-debug.apk"
    exit
fi

# One signing key for good: Android only installs an update over an app that
# was signed with the same one.
sign_dir="${XDG_DATA_HOME:-"$HOME/.local/share"}/unfurl/signing"
if [[ ! -f "$sign_dir/reader.p12" ]]; then
    echo "No signing key in $sign_dir, making a new one."
    (
        umask 077
        mkdir -p "$sign_dir"
        node -e 'process.stdout.write(crypto.randomBytes(32).toString("hex"))' > "$sign_dir/password"
        keytool -genkeypair -noprompt -storetype PKCS12 -keystore "$sign_dir/reader.p12" \
            -storepass:file "$sign_dir/password" -alias reader -keyalg RSA -keysize 3072 \
            -validity 10000 -dname "CN=Unfurl (Local Build)"
    )
fi

# Gradle reads the key from a file that is there only while it builds.
trap 'rm -f android/key.properties' EXIT
(
    umask 077
    password=$(tr -d '\r\n' < "$sign_dir/password")
    printf 'storeFile=%s\nstorePassword=%s\nkeyAlias=reader\nkeyPassword=%s\n' \
        "$sign_dir/reader.p12" "$password" "$password" > android/key.properties
)
flutter build apk --release --target-platform android-arm,android-arm64
cp build/app/outputs/flutter-apk/app-release.apk dist/Unfurl.apk
echo "Built dist/Unfurl.apk"
