#!/usr/bin/env bash
# Builds dist/Unfurl.apk: the web app (web/) inside a small native shell
# (android/).
#   APK_DEBUG=1  marks the APK debuggable so the WebView can be inspected.
#   KOODO_DIR    where the Koodo Reader files come from (default: koodo/ in
#                this project; a full Koodo Reader checkout also works).
#                See NOTICE.md.
set -euo pipefail

project_dir=$(cd "$(dirname "$0")" && pwd)
KOODO_DIR=$(cd "${KOODO_DIR:-"$project_dir/koodo"}" && pwd)
export KOODO_DIR
sdk_dir=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-"$HOME/Android/Sdk"}}
build_tools="$sdk_dir/build-tools/35.0.0"
android_jar="$sdk_dir/platforms/android-35/android.jar"
if [[ -z "${JAVA_HOME:-}" && -d "$HOME/Android/jdk-21" ]]; then
    export JAVA_HOME="$HOME/Android/jdk-21"
fi
if [[ -n "${JAVA_HOME:-}" ]]; then
    export PATH="$JAVA_HOME/bin:$PATH"
fi

for tool in javac jar java keytool npm python3 openssl flock; do
    command -v "$tool" > /dev/null || { echo "Missing tool: $tool" >&2; exit 1; }
done
for tool in aapt2 d8 zipalign apksigner; do
    test -x "$build_tools/$tool" || { echo "Missing Android build tool: $build_tools/$tool" >&2; exit 1; }
done
test -f "$android_jar" || { echo "Missing platform: $android_jar" >&2; exit 1; }
test -f "$KOODO_DIR/LICENSE" || { echo "No Koodo Reader files at $KOODO_DIR (see NOTICE.md)" >&2; exit 1; }

exec 8<"$project_dir"
flock -x 8
(
    cd "$project_dir/web"
    npm ci --no-fund --no-audit
    npm run build
)
test -s "$project_dir/web/dist/index.html"

mkdir -p "$project_dir/dist"
work=$(mktemp -d "$project_dir/dist/.build.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/classes" "$work/dex" "$work/assets"
cp -R "$project_dir/web/dist/." "$work/assets/"
# The reading engine is Koodo Reader's, so the app ships its licence (AGPL-3.0)
# and the list of what it takes from Koodo Reader and other projects.
cp "$KOODO_DIR/LICENSE" "$work/assets/LICENSE.txt"
cp "$project_dir/NOTICE.md" "$work/assets/NOTICE.md"

"$build_tools/aapt2" compile --dir "$project_dir/android/res" -o "$work/resources.zip"
link_flags=()
if [[ "${APK_DEBUG:-}" == 1 ]]; then
    link_flags+=(--debug-mode)
fi
"$build_tools/aapt2" link -I "$android_jar" --manifest "$project_dir/android/AndroidManifest.xml" \
    "${link_flags[@]}" -A "$work/assets" -o "$work/unsigned.apk" "$work/resources.zip"
javac --release 8 -encoding UTF-8 -Xlint:-options -cp "$android_jar" -d "$work/classes" \
    "$project_dir"/android/java/app/unfurl/*.java
jar cf "$work/classes.jar" -C "$work/classes" .
"$build_tools/d8" --release --min-api 28 --lib "$android_jar" --output "$work/dex" "$work/classes.jar"
python3 - "$work/unsigned.apk" "$work/dex/classes.dex" <<'PY'
from sys import argv
from zipfile import ZipFile, ZIP_DEFLATED
with ZipFile(argv[1], "a") as apk:
    apk.write(argv[2], "classes.dex", compress_type=ZIP_DEFLATED)
PY
"$build_tools/zipalign" -f 4 "$work/unsigned.apk" "$work/aligned.apk"

# Keep a stable local signing identity so later builds can update installed copies.
sign_dir="${XDG_DATA_HOME:-"$HOME/.local/share"}/unfurl/signing"
(
    umask 077
    mkdir -p "$sign_dir"
    exec 9>"$sign_dir/build.lock"
    flock -x 9
    if [[ ! -f "$sign_dir/reader.p12" ]]; then
        key_tmp=$(mktemp -d "$sign_dir/.key.XXXXXXXX")
        trap 'rm -rf -- "$key_tmp"' EXIT
        openssl rand -hex 32 > "$sign_dir/password"
        keytool -genkeypair -noprompt -storetype PKCS12 -keystore "$key_tmp/reader.p12" \
            -storepass:file "$sign_dir/password" -alias reader -keyalg RSA -keysize 3072 \
            -validity 10000 -dname "CN=Unfurl (Local Build)"
        mv "$key_tmp/reader.p12" "$sign_dir/reader.p12"
    fi
    "$build_tools/apksigner" sign --ks "$sign_dir/reader.p12" --ks-key-alias reader \
        --ks-pass "file:$sign_dir/password" --v4-signing-enabled false \
        --out "$work/signed.apk" "$work/aligned.apk"
)
"$build_tools/zipalign" -c 4 "$work/signed.apk"
"$build_tools/apksigner" verify --verbose "$work/signed.apk"
chmod 644 "$work/signed.apk"
mv -f "$work/signed.apk" "$project_dir/dist/Unfurl.apk"
echo "Built $project_dir/dist/Unfurl.apk"
