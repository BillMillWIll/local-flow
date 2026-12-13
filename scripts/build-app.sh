#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_DIR="$BUILD_DIR/Local Flow.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
WHISPER_DIR="$RESOURCES_DIR/whisper"
WHISPER_BIN_DIR="$WHISPER_DIR/bin"
WHISPER_LIB_DIR="$WHISPER_DIR/lib"
LICENSES_DIR="$RESOURCES_DIR/licenses"
CRISPASR_DIR="$RESOURCES_DIR/crispasr"
# CrispASR (MIT) führt Cohere Transcribe 2 aus. Es bringt sein eigenes,
# statisch gelinktes ggml mit Metal mit und liegt deshalb getrennt von den
# whisper.cpp-Backends. Version und Prüfsumme sind fest; eine neue Version
# braucht einen neuen Portabilitätstest.
CRISPASR_VERSION="0.8.59"
CRISPASR_SHA256="ca9f6356d01b288672d8ab2c7ecedbd8b7e87f2ed03ea31ed1aed735652dba08"
CRISPASR_URL="https://github.com/CrispStrobe/CrispASR/releases/download/v$CRISPASR_VERSION/crispasr-macos-arm64.tar.gz"
VENDOR_DIR="$BUILD_DIR/vendor"
ICONSET_DIR="$BUILD_DIR/LocalFlow.iconset"
VERSION="$(tr -d '[:space:]' < "$ROOT_DIR/VERSION")"
BUILD_NUMBER="${BUILD_NUMBER:-1}"

WHISPER_PREFIX="$(brew --prefix whisper-cpp 2>/dev/null || true)"
GGML_PREFIX="$(brew --prefix ggml 2>/dev/null || true)"
LIBOMP_PREFIX="$(brew --prefix libomp 2>/dev/null || true)"

if [[ -z "$WHISPER_PREFIX" || -z "$GGML_PREFIX" || -z "$LIBOMP_PREFIX" ]]; then
    echo "Für den Release-Build werden whisper-cpp, ggml und libomp via Homebrew benötigt." >&2
    echo "Installation: brew install whisper-cpp libomp" >&2
    exit 1
fi

# ggml trägt seine Hauptversion im Bibliotheksnamen (0.x: libggml.0.dylib,
# 1.x: libggml.1.dylib). Der Name kommt deshalb aus dem installierten Paket;
# Homebrew hob den GitHub-Runner am 13.12.2026 auf ggml 1.2.0.
GGML_LIBS=( "$GGML_PREFIX"/lib/libggml.<->.dylib(N) )
GGML_BASE_LIBS=( "$GGML_PREFIX"/lib/libggml-base.<->.dylib(N) )
if [[ ${#GGML_LIBS} -ne 1 || ${#GGML_BASE_LIBS} -ne 1 ]]; then
    echo "Abbruch: libggml/libggml-base unter $GGML_PREFIX/lib nicht eindeutig gefunden." >&2
    exit 1
fi
GGML_LIB="${GGML_LIBS[1]:t}"
GGML_BASE_LIB="${GGML_BASE_LIBS[1]:t}"

cd "$ROOT_DIR"
swift build -c release

mkdir -p "$VENDOR_DIR"
CRISPASR_ARCHIVE="$VENDOR_DIR/crispasr-$CRISPASR_VERSION-macos-arm64.tar.gz"
crispasr_archive_valid() {
    [[ -f "$CRISPASR_ARCHIVE" ]] && echo "$CRISPASR_SHA256  $CRISPASR_ARCHIVE" | shasum -a 256 -c - >/dev/null 2>&1
}
if ! crispasr_archive_valid; then
    curl -fsSL --retry 3 -o "$CRISPASR_ARCHIVE.part" "$CRISPASR_URL"
    mv "$CRISPASR_ARCHIVE.part" "$CRISPASR_ARCHIVE"
fi
if ! crispasr_archive_valid; then
    echo "Abbruch: Prüfsumme von CrispASR $CRISPASR_VERSION stimmt nicht." >&2
    exit 1
fi
CRISPASR_SOURCE="$VENDOR_DIR/crispasr-$CRISPASR_VERSION"
rm -rf "$CRISPASR_SOURCE"
mkdir -p "$CRISPASR_SOURCE"
tar -xzf "$CRISPASR_ARCHIVE" -C "$CRISPASR_SOURCE"
CRISPASR_SOURCE="$CRISPASR_SOURCE/crispasr-macos-arm64"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$WHISPER_BIN_DIR" "$WHISPER_LIB_DIR" "$LICENSES_DIR" "$CRISPASR_DIR"
cp ".build/release/LocalFlow" "$MACOS_DIR/LocalFlow"
cp -L "$WHISPER_PREFIX/bin/whisper-cli" "$WHISPER_BIN_DIR/whisper-cli"
cp -L "$WHISPER_PREFIX/bin/parakeet-cli" "$WHISPER_BIN_DIR/parakeet-cli"
cp -L "$WHISPER_PREFIX/lib/libwhisper.1.dylib" "$WHISPER_LIB_DIR/libwhisper.1.dylib"
cp -L "$WHISPER_PREFIX/lib/libparakeet.1.dylib" "$WHISPER_LIB_DIR/libparakeet.1.dylib"
# ggml >= 0.20 lädt Metal- und CPU-Backends zur Laufzeit aus einzelnen
# Bibliotheken. ggml sucht sie zuerst im einkompilierten Homebrew-Ordner und
# dann neben dem ausführenden Programm. Ohne sie im Bundle fände die App auf
# Macs ohne Homebrew kein Rechen-Backend, deshalb liegen sie neben den Tools.
GGML_BACKENDS=()
for backend in "$GGML_PREFIX"/libexec/libggml-*.so; do
    [[ -f "$backend" ]] || continue
    cp -L "$backend" "$WHISPER_BIN_DIR/$(basename "$backend")"
    GGML_BACKENDS+=("$WHISPER_BIN_DIR/$(basename "$backend")")
done
if [[ ${#GGML_BACKENDS[@]} -eq 0 ]]; then
    echo "Abbruch: Keine ggml-Backends unter $GGML_PREFIX/libexec gefunden." >&2
    exit 1
fi
cp -L "$GGML_PREFIX/lib/$GGML_LIB" "$WHISPER_LIB_DIR/$GGML_LIB"
cp -L "$GGML_PREFIX/lib/$GGML_BASE_LIB" "$WHISPER_LIB_DIR/$GGML_BASE_LIB"
cp -L "$LIBOMP_PREFIX/lib/libomp.dylib" "$WHISPER_LIB_DIR/libomp.dylib"
chmod u+w "$WHISPER_LIB_DIR/"*.dylib "$WHISPER_BIN_DIR/"*.so
cp "$WHISPER_PREFIX/LICENSE" "$LICENSES_DIR/whisper.cpp-LICENSE.txt"
cp "$GGML_PREFIX/LICENSE" "$LICENSES_DIR/ggml-LICENSE.txt"
cp "$ROOT_DIR/ThirdParty/libomp-LICENSE.txt" "$LICENSES_DIR/libomp-LICENSE.txt"
cp "$ROOT_DIR/THIRD-PARTY-NOTICES.md" "$LICENSES_DIR/THIRD-PARTY-NOTICES.md"
cp "$ROOT_DIR/LICENSE" "$LICENSES_DIR/Local-Flow-LICENSE.txt"
cp "$CRISPASR_SOURCE/crispasr" "$CRISPASR_DIR/crispasr"
cp "$CRISPASR_SOURCE/libc2pa_c.dylib" "$CRISPASR_DIR/libc2pa_c.dylib"
chmod 755 "$CRISPASR_DIR/crispasr"
chmod u+w "$CRISPASR_DIR/libc2pa_c.dylib"
cp "$CRISPASR_SOURCE/LICENSE" "$LICENSES_DIR/CrispASR-LICENSE.txt"
cp "$CRISPASR_SOURCE/THIRD_PARTY_NOTICES.txt" "$LICENSES_DIR/CrispASR-THIRD-PARTY-NOTICES.txt"
cp "$ROOT_DIR/ThirdParty/c2pa-rs-LICENSE-MIT.txt" "$LICENSES_DIR/c2pa-rs-LICENSE-MIT.txt"
# Der CI-Build von CrispASR trägt einen absoluten Suchpfad seines Build-Rechners
# (/Users/runner/...). Auf fremden Macs wäre das ein Ort, aus dem sich eine
# Bibliothek unterschieben ließe; nur @loader_path bleibt.
for rpath in $(otool -l "$CRISPASR_DIR/crispasr" | awk '/cmd LC_RPATH/ {getline; getline; print $2}'); do
    if [[ "$rpath" == /* ]]; then
        install_name_tool -delete_rpath "$rpath" "$CRISPASR_DIR/crispasr"
    fi
done

rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" \
        "$ROOT_DIR/Assets/LocalFlowIcon-1024.png" \
        --out "$ICONSET_DIR/icon_${size}x${size}.png" >/dev/null
    double_size=$((size * 2))
    sips -z "$double_size" "$double_size" \
        "$ROOT_DIR/Assets/LocalFlowIcon-1024.png" \
        --out "$ICONSET_DIR/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/LocalFlow.icns"
rm -rf "$ICONSET_DIR"

chmod 755 "$WHISPER_BIN_DIR/whisper-cli" "$WHISPER_BIN_DIR/parakeet-cli"

for tool in whisper-cli parakeet-cli; do
    install_name_tool \
        -change "$GGML_PREFIX/lib/$GGML_LIB" "@rpath/$GGML_LIB" \
        -change "$GGML_PREFIX/lib/$GGML_BASE_LIB" "@rpath/$GGML_BASE_LIB" \
        -change "$WHISPER_PREFIX/lib/libparakeet.1.dylib" "@rpath/libparakeet.1.dylib" \
        -change "$WHISPER_PREFIX/lib/libwhisper.1.dylib" "@rpath/libwhisper.1.dylib" \
        "$WHISPER_BIN_DIR/$tool"
done
install_name_tool \
    -id "@rpath/libparakeet.1.dylib" \
    -change "$GGML_PREFIX/lib/$GGML_LIB" "@rpath/$GGML_LIB" \
    -change "$GGML_PREFIX/lib/$GGML_BASE_LIB" "@rpath/$GGML_BASE_LIB" \
    "$WHISPER_LIB_DIR/libparakeet.1.dylib"
for backend in "${GGML_BACKENDS[@]}"; do
    install_name_tool \
        -id "@rpath/$(basename "$backend")" \
        -change "$GGML_PREFIX/lib/$GGML_LIB" "@rpath/$GGML_LIB" \
        -change "$GGML_PREFIX/lib/$GGML_BASE_LIB" "@rpath/$GGML_BASE_LIB" \
        -change "$LIBOMP_PREFIX/lib/libomp.dylib" "@rpath/libomp.dylib" \
        "$backend"
    # Backends werden per dlopen geladen; ihre @rpath-Verweise auf libggml
    # löst der Suchpfad des Tools (@loader_path/../lib) auf.
done
install_name_tool \
    -id "@rpath/libwhisper.1.dylib" \
    -change "$GGML_PREFIX/lib/$GGML_LIB" "@rpath/$GGML_LIB" \
    -change "$GGML_PREFIX/lib/$GGML_BASE_LIB" "@rpath/$GGML_BASE_LIB" \
    "$WHISPER_LIB_DIR/libwhisper.1.dylib"
install_name_tool \
    -id "@rpath/$GGML_LIB" \
    "$WHISPER_LIB_DIR/$GGML_LIB"
install_name_tool \
    -id "@rpath/$GGML_BASE_LIB" \
    -change "$LIBOMP_PREFIX/lib/libomp.dylib" "@rpath/libomp.dylib" \
    "$WHISPER_LIB_DIR/$GGML_BASE_LIB"
install_name_tool \
    -id "@rpath/libomp.dylib" \
    "$WHISPER_LIB_DIR/libomp.dylib"

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>LocalFlow</string>
    <key>CFBundleIdentifier</key>
    <string>de.artmotion.localflow</string>
    <key>CFBundleName</key>
    <string>Local Flow</string>
    <key>CFBundleDisplayName</key>
    <string>Local Flow</string>
    <key>CFBundleIconFile</key>
    <string>LocalFlow</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>__VERSION__</string>
    <key>CFBundleVersion</key>
    <string>__BUILD_NUMBER__</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.productivity</string>
    <key>NSMicrophoneUsageDescription</key>
    <string>Local Flow benötigt das Mikrofon für die lokale Spracheingabe.</string>
    <key>NSSpeechRecognitionUsageDescription</key>
    <string>Local Flow nutzt die Spracherkennung von macOS, um Diktate lokal in Text umzuwandeln.</string>
</dict>
</plist>
PLIST

sed -i '' \
    -e "s/__VERSION__/$VERSION/g" \
    -e "s/__BUILD_NUMBER__/$BUILD_NUMBER/g" \
    "$CONTENTS_DIR/Info.plist"

# libggml hat den Homebrew-Backend-Ordner fest einkompiliert und durchsucht
# ihn vor dem eigenen Programmordner. Auf einem Mac mit Homebrew lädt das
# Bundle sonst fremde Backends und stürzt bei VAD ab (zwei libggml-base im
# Prozess). Der Pfad wird deshalb im Bundle auf einen nicht existierenden
# Ordner umgeschrieben; ggml fällt dann auf den Programmordner zurück.
GGML_BACKEND_DIR_COMPILED="$(cd "$GGML_PREFIX/libexec" && pwd -P)"
python3 - "$WHISPER_LIB_DIR/$GGML_LIB" "$GGML_BACKEND_DIR_COMPILED" <<'PY'
import sys
path, compiled = sys.argv[1], sys.argv[2].encode()
data = open(path, "rb").read()
count = data.count(compiled + b"\0")
if count != 1:
    sys.exit(f"Abbruch: Backend-Pfad {compiled!r} {count}x in libggml gefunden, erwartet 1x.")
replacement = b"/dev/null/local-flow-no-brew"
if len(replacement) > len(compiled):
    sys.exit("Abbruch: Ersatzpfad ist länger als der einkompilierte Pfad.")
data = data.replace(compiled + b"\0", replacement + b"\0" * (len(compiled) - len(replacement) + 1))
open(path, "wb").write(data)
PY

codesign --force --sign - "$WHISPER_LIB_DIR/libomp.dylib"
codesign --force --sign - "$WHISPER_LIB_DIR/$GGML_BASE_LIB"
codesign --force --sign - "$WHISPER_LIB_DIR/$GGML_LIB"
codesign --force --sign - "$WHISPER_LIB_DIR/libwhisper.1.dylib"
codesign --force --sign - "$WHISPER_LIB_DIR/libparakeet.1.dylib"
for backend in "${GGML_BACKENDS[@]}"; do
    codesign --force --sign - "$backend"
done
codesign --force --sign - "$WHISPER_BIN_DIR/whisper-cli"
codesign --force --sign - "$WHISPER_BIN_DIR/parakeet-cli"
codesign --force --sign - "$CRISPASR_DIR/libc2pa_c.dylib"
codesign --force --sign - "$CRISPASR_DIR/crispasr"

codesign \
    --force \
    --deep \
    --sign - \
    --identifier de.artmotion.localflow \
    --requirements '=designated => identifier "de.artmotion.localflow"' \
    "$APP_DIR"

codesign --verify --deep --strict "$APP_DIR"
echo "$APP_DIR"
