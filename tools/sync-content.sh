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
for d in "$DEST"/*/; do
  [ -d "$d" ] || continue
  [ "$(basename "$d")" = sample ] || rm -rf "$d"
done
case "${1:-}" in
  --clean) echo "Nur Beispielpaket."; exit 0 ;;
  "") ;;
  *) echo "Aufruf: tools/sync-content.sh [--clean]" >&2; exit 2 ;;
esac
N=0
for m in content-sources/*/content/manifest.json; do
  [ -f "$m" ] || continue
  SRC=$(dirname "$m")
  ID=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["id"])' "$m")
  case "$ID" in sample|""|*[!a-z0-9-]*) echo "Ungültige Kennung „${ID}“ in $m" >&2; exit 1 ;; esac
  [ ! -e "$DEST/$ID" ] || { echo "Kennung $ID doppelt ($m)" >&2; exit 1; }
  mkdir -p "$DEST/$ID"
  cp "$SRC"/*.json "$DEST/$ID/"
  N=$((N + 1)); echo "$ID v$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$m") aus $SRC"
done
[ "$N" -gt 0 ] || echo "Keine Quellen in content-sources/, die App zeigt das Beispielpaket."
