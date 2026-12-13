#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

FORBIDDEN_TRACKED_PATTERN='(^|/)(\.env($|\.)|private|credentials|secrets|release-private)(/|$)|\.(key|pem|p12|mobileprovision|bin|wav|mp3|m4a)$'
SECRET_PATTERN='(api[_-]?key|client[_-]?secret|access[_-]?token|refresh[_-]?token|password|passwd|private[_-]?key|BEGIN (RSA|OPENSSH|EC) PRIVATE KEY|sk-[A-Za-z0-9]{16,})'

if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    tracked_files="$(git ls-files)"
    if print -r -- "$tracked_files" | grep -Eiq "$FORBIDDEN_TRACKED_PATTERN"; then
        echo "Abbruch: Eine private oder generierte Datei wird von Git verfolgt." >&2
        print -r -- "$tracked_files" | grep -Ei "$FORBIDDEN_TRACKED_PATTERN" >&2
        exit 1
    fi
fi

# rg endet mit 0 bei Treffern, 1 ohne Treffer und sonst mit einem Fehler.
# Ein fehlendes rg oder ein Lesefehler darf nicht als „sauber“ gelten.
if ! command -v rg >/dev/null 2>&1; then
    echo "Abbruch: ripgrep fehlt für den Geheimnis-Scan. Installation: brew install ripgrep" >&2
    exit 1
fi
secret_scan_status=0
rg --hidden -n -i "$SECRET_PATTERN" \
    -g '!/.git/**' \
    -g '!/.build/**' \
    -g '!/build/**' \
    -g '!/dist/**' \
    -g '!scripts/check-release.sh' \
    . || secret_scan_status=$?
case "$secret_scan_status" in
    0)
        echo "Abbruch: Möglicher Schlüssel oder Zugangswert gefunden." >&2
        exit 1
        ;;
    1)
        ;;
    *)
        echo "Abbruch: Geheimnis-Scan fehlgeschlagen (rg-Status $secret_scan_status)." >&2
        exit 1
        ;;
esac

swift test
"$ROOT_DIR/scripts/test-dmg-layout.sh"
"$ROOT_DIR/scripts/test-app-permissions.sh"

echo "Release-Check bestanden."
