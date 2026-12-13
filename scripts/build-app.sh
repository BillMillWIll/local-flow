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

# whisper.cpp (MIT) mit seinem eingebauten ggml baut Local Flow selbst:
# statisch, Metal eingebettet, ohne OpenMP, für macOS 14. Homebrew liefert
# whisper.cpp nur noch für das jeweils neueste macOS (minos 26); diese
# Programme starten auf macOS 14 und 15 nicht. Version und Prüfsumme sind
# fest, eine neue Version braucht einen neuen Portabilitätstest.
MACOS_DEPLOYMENT_TARGET="14.0"
WHISPER_VERSION="1.9.6"
WHISPER_SHA256="7ab15dc88022d2425ad94dcffd8abbf1b6d7018089b4e48d6b40780738e0b445"
WHISPER_URL="https://github.com/ggml-org/whisper.cpp/archive/refs/tags/v$WHISPER_VERSION.tar.gz"

if ! command -v cmake >/dev/null 2>&1; then
    echo "Für den Release-Build wird cmake benötigt. Installation: brew install cmake" >&2
    exit 1
fi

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

WHISPER_ARCHIVE="$VENDOR_DIR/whisper.cpp-$WHISPER_VERSION.tar.gz"
whisper_archive_valid() {
    [[ -f "$WHISPER_ARCHIVE" ]] && echo "$WHISPER_SHA256  $WHISPER_ARCHIVE" | shasum -a 256 -c - >/dev/null 2>&1
}
if ! whisper_archive_valid; then
    curl -fsSL --retry 3 -o "$WHISPER_ARCHIVE.part" "$WHISPER_URL"
    mv "$WHISPER_ARCHIVE.part" "$WHISPER_ARCHIVE"
fi
if ! whisper_archive_valid; then
    echo "Abbruch: Prüfsumme von whisper.cpp $WHISPER_VERSION stimmt nicht." >&2
    exit 1
fi
WHISPER_SOURCE="$VENDOR_DIR/whisper.cpp-$WHISPER_VERSION"
WHISPER_BUILD="$VENDOR_DIR/whisper.cpp-$WHISPER_VERSION-build"
WHISPER_CMAKE_ARGS=(
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOS_DEPLOYMENT_TARGET"
    -DCMAKE_OSX_ARCHITECTURES=arm64
    -DBUILD_SHARED_LIBS=OFF
    -DGGML_METAL=ON
    -DGGML_METAL_EMBED_LIBRARY=ON
    -DGGML_OPENMP=OFF
    -DGGML_BLAS=ON
    -DGGML_NATIVE=OFF
    -DGGML_CCACHE=OFF
    -DWHISPER_BUILD_TESTS=OFF
    -DWHISPER_BUILD_SERVER=OFF
    -DWHISPER_SDL2=OFF
    -DWHISPER_BUILD_EXAMPLES=ON
)
WHISPER_STAMP="$WHISPER_VERSION ${WHISPER_CMAKE_ARGS[*]}"
# Der Bau dauert etwa 30 Sekunden; er wird wiederverwendet, solange Version
# und Einstellungen gleich sind.
if [[ ! -x "$WHISPER_BUILD/bin/whisper-cli" || ! -x "$WHISPER_BUILD/bin/parakeet-cli" \
    || ! -f "$WHISPER_SOURCE/LICENSE" \
    || "$(cat "$WHISPER_BUILD/local-flow-stamp" 2>/dev/null)" != "$WHISPER_STAMP" ]]; then
    rm -rf "$WHISPER_SOURCE" "$WHISPER_BUILD"
    mkdir -p "$WHISPER_SOURCE"
    tar -xzf "$WHISPER_ARCHIVE" -C "$WHISPER_SOURCE" --strip-components 1
    cmake -S "$WHISPER_SOURCE" -B "$WHISPER_BUILD" "${WHISPER_CMAKE_ARGS[@]}" >/dev/null
    cmake --build "$WHISPER_BUILD" --config Release -j "$(sysctl -n hw.ncpu)" \
        --target whisper-cli parakeet-cli >/dev/null
    print -r -- "$WHISPER_STAMP" > "$WHISPER_BUILD/local-flow-stamp"
fi

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$WHISPER_BIN_DIR" "$LICENSES_DIR" "$CRISPASR_DIR"
cp ".build/release/LocalFlow" "$MACOS_DIR/LocalFlow"
cp "$WHISPER_BUILD/bin/whisper-cli" "$WHISPER_BIN_DIR/whisper-cli"
cp "$WHISPER_BUILD/bin/parakeet-cli" "$WHISPER_BIN_DIR/parakeet-cli"
cp "$WHISPER_SOURCE/LICENSE" "$LICENSES_DIR/whisper.cpp-LICENSE.txt"
# ggml liegt als Teil von whisper.cpp unter derselben MIT-Lizenz bei.
cp "$WHISPER_SOURCE/LICENSE" "$LICENSES_DIR/ggml-LICENSE.txt"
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

# Jede Datei im Bundle muss auf dem zugesagten macOS starten und darf nichts
# aus Homebrew brauchen; sonst geht ein Paket raus, das nur auf dem Bau-Mac
# läuft.
autoload -Uz is-at-least
for binary in "$MACOS_DIR/LocalFlow" "$WHISPER_BIN_DIR/whisper-cli" "$WHISPER_BIN_DIR/parakeet-cli" \
    "$CRISPASR_DIR/crispasr" "$CRISPASR_DIR/libc2pa_c.dylib"; do
    minos="$(otool -l "$binary" | awk '/LC_BUILD_VERSION/ {found = 1} found && /minos/ {print $2; exit}')"
    if [[ -z "$minos" ]] || ! is-at-least "$minos" "$MACOS_DEPLOYMENT_TARGET"; then
        echo "Abbruch: $(basename "$binary") verlangt macOS ${minos:-unbekannt}, zugesagt ist $MACOS_DEPLOYMENT_TARGET." >&2
        exit 1
    fi
    if otool -L "$binary" | tail -n +2 | grep -Eq '/opt/homebrew|/usr/local'; then
        echo "Abbruch: $(basename "$binary") hängt von Homebrew ab." >&2
        exit 1
    fi
done
echo "$APP_DIR"
