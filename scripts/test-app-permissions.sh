#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/build/Local Flow.app"

"$ROOT_DIR/scripts/build-app.sh" >/dev/null

# Eingebettete Programme und Bibliotheken müssen für den Besitzer schreibbar
# sein, sonst scheitert das Ersetzen der App beim Update.
for embedded in "$APP_DIR/Contents/Resources/whisper/bin/"* "$APP_DIR/Contents/Resources/crispasr/"*; do
    if [[ ! -w "$embedded" ]]; then
        echo "Eingebettete Datei ist für den Besitzer nicht schreibbar: $embedded" >&2
        exit 1
    fi
done

echo "App-Dateirechte-Test bestanden."
