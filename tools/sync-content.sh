#!/bin/sh
# Kopiert private Inhalte ins App-Bundle (Kernel/Resources/Content.bundle/<quelle>, nicht eingecheckt).
#
#   tools/sync-content.sh            alle Quellen aus content-sources/*/content
#   tools/sync-content.sh --clean    nur das Beispielpaket behalten
#
# Einrichten: die Inhalts-Repos nach content-sources/ klonen, etwa
#   git clone <repo> content-sources/core
# Die Kennung der Quelle steht in ihrer manifest.json.
set -eu
cd "$(dirname "$0")/.."
DEST=Kernel/Resources/Content.bundle
case "${1:-}" in
  ""|--clean) ;;
  *) echo "Aufruf: tools/sync-content.sh [--clean]" >&2; exit 2 ;;
esac

# Erst alles außerhalb von Kernel/ sammeln und prüfen, dann tauschen
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
trap 'exit 1' HUP INT TERM
N=0
if [ "${1:-}" != --clean ]; then
  for m in content-sources/*/content/manifest.json; do
    [ -f "$m" ] || continue
    SRC=$(dirname "$m")
    # Kennung wie in der App prüfen; alle Pakete müssen da und lesbar sein
    ID=$(python3 -I - "$m" <<'PY'
import json, os, re, sys
m = json.load(open(sys.argv[1]))
i = m.get('id', '')
if not isinstance(i, str) or not re.fullmatch(r'[a-z0-9]+(-[a-z0-9]+)*', i) or i == 'sample':
    sys.exit(f'Ungültige Kennung {i!r}')
for p in m['packs']:
    json.load(open(os.path.join(os.path.dirname(sys.argv[1]), p['file'])))
print(i)
PY
) || { echo "$m ist nicht verwendbar, nichts geändert." >&2; exit 1; }
    [ ! -e "$TMP/$ID" ] || { echo "Kennung $ID doppelt ($m), nichts geändert." >&2; exit 1; }
    mkdir "$TMP/$ID"
    cp "$SRC"/*.json "$TMP/$ID/"
    N=$((N + 1)); echo "$ID v$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$m") aus $SRC"
  done
fi

for d in "$DEST"/*; do
  [ -e "$d" ] || [ -L "$d" ] || continue
  [ "$(basename "$d")" != sample ] || continue
  # Symlinks nur lösen, nie durch sie hindurch löschen
  if [ -L "$d" ]; then rm "$d"; else rm -rf "$d"; fi
done
for d in "$TMP"/*; do
  [ -d "$d" ] || continue
  cp -R "$d" "$DEST/"
done
[ "$N" -gt 0 ] || echo "Keine private Quelle, die App zeigt das Beispielpaket."
