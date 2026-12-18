#!/usr/bin/env bash
# Builds build/runegrinder.apk: an Android APK wrapping the exported web build
# in a WebView (local asset server via shouldInterceptRequest).
#
# Why this exists: a *native* Godot Android export needs Godot's official
# android export templates and the Android NDK, both of which are distributed
# from hosts this sandbox cannot reach. Everything below is assembled from
# sources that ARE reachable (GitHub repos, PyPI).
#
# Prereqs: git, curl, python3, pip. One-time downloads ~700 MB.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-/tmp/runegrinder-apk-build}"
JH="${JH:-/usr/local/lib/python3.11/dist-packages/jdk4py/java-runtime}"
SDK="$WORK/android-sdk"
ECJ="$WORK/ecj.jar"
BT="$SDK/build-tools/36.1.0"
AJ="$SDK/platforms/android-33/android.jar"
export PATH="$JH/bin:$PATH"

mkdir -p "$WORK"

# --- 0. toolchain (cached across runs) ---
if [ ! -x "$JH/bin/java" ]; then
  pip3 install --break-system-packages jdk4py
fi
if [ ! -d "$SDK/build-tools" ]; then
  git clone --depth 1 --filter=blob:none --sparse \
    https://github.com/ItzVladik/android-sdk.git "$SDK"
  git -C "$SDK" sparse-checkout set build-tools platform-tools platforms cmdline-tools
fi
if [ ! -f "$ECJ" ]; then
  # ecj: the Eclipse Java Compiler (no javac in jdk4py's trimmed runtime)
  git clone --depth 1 --filter=blob:none --sparse \
    https://github.com/chriskmanx/qmole-packages.git "$WORK/qmole"
  git -C "$WORK/qmole" sparse-checkout set DEBS/DEVELOPMENT/uk.qmole.ecj
  cp "$WORK/qmole/DEBS/DEVELOPMENT/uk.qmole.ecj/usr/bin/ecj-3.2.0.jar" "$ECJ"
fi

# --- 1. web build must exist ---
[ -f "$ROOT/build/web/index.html" ] || {
  echo "Export the Web preset first:" >&2
  echo "  godot --headless --path $ROOT --export-release Web build/web/index.html" >&2
  exit 1
}

# --- 2. compile the WebView wrapper ---
rm -rf "$WORK/classes" "$WORK/dex" && mkdir -p "$WORK/classes" "$WORK/dex"
java -jar "$ECJ" -nowarn -bootclasspath "$AJ" -d "$WORK/classes" \
  "$ROOT/tools/android_wrapper/MainActivity.java"

# --- 3. dex ---
"$BT/d8" --release --min-api 24 --lib "$AJ" --output "$WORK/dex" \
  "$WORK/classes/com/runegrinder/game/MainActivity.class" \
  "$WORK/classes/com/runegrinder/game/MainActivity\$1.class"

# --- 4. manifest -> apk skeleton ---
"$BT/aapt2" link -o "$WORK/base.apk" -I "$AJ" \
  --manifest "$ROOT/tools/android_wrapper/AndroidManifest.xml" \
  --min-sdk-version 24 --target-sdk-version 33 \
  --version-code 1 --version-name 0.1.0 --auto-add-overlay

# --- 5. inject dex + web assets ---
python3 - "$WORK" "$ROOT/build/web" << 'EOF'
import os, sys, zipfile
work, web = sys.argv[1], sys.argv[2]
zin = zipfile.ZipFile(os.path.join(work, 'base.apk'), 'r')
zout = zipfile.ZipFile(os.path.join(work, 'packed.apk'), 'w', zipfile.ZIP_DEFLATED)
for item in zin.infolist():
    zout.writestr(item, zin.read(item.filename))
zin.close()
zout.write(os.path.join(work, 'dex/classes.dex'), 'classes.dex')
big = ('.wasm', '.pck', '.png')
for root, _dirs, files in os.walk(web):
    for f in files:
        full = os.path.join(root, f)
        arc = 'web/' + os.path.relpath(full, web)
        zout.write(full, arc, zipfile.ZIP_STORED if f.endswith(big) else zipfile.ZIP_DEFLATED)
zout.close()
print('packed', os.path.getsize(os.path.join(work, 'packed.apk')) // 1000000, 'MB')
EOF

# --- 6. align + sign (debug keystore, alias androiddebugkey / pass android) ---
"$BT/zipalign" -f -p 4 "$WORK/packed.apk" "$WORK/aligned.apk"
if [ ! -f "$WORK/debug.keystore" ]; then
  keytool -genkeypair -keystore "$WORK/debug.keystore" \
    -storepass android -keypass android -alias androiddebugkey \
    -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Android Debug,O=Android,C=US"
fi
"$BT/apksigner" sign --ks "$WORK/debug.keystore" --ks-pass pass:android \
  --ks-key-alias androiddebugkey --key-pass pass:android "$WORK/aligned.apk"
"$BT/apksigner" verify "$WORK/aligned.apk"

mkdir -p "$ROOT/build"
cp "$WORK/aligned.apk" "$ROOT/build/runegrinder.apk"
cp "$WORK/debug.keystore" "$ROOT/build/debug.keystore"
echo "OK -> $ROOT/build/runegrinder.apk"
