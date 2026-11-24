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

# Erst alles außerhalb von Kernel/ sammeln und prüfen, dann per mv tauschen. build/ ist nicht eingecheckt und
# liegt auf demselben Volume. Bricht der Tausch ab, kommt der alte Stand zurück.
mkdir -p build
TMP=$(mktemp -d build/sync-content.XXXXXX)
PHASE=0   # 0 nichts getauscht, 1 alter Stand wird ausgelagert, 2 neuer Stand wird eingesetzt
cleanup() {
  RC=$?
  trap '' HUP INT TERM
  set +e
  BAD=
  if [ "$PHASE" = 2 ]; then
    for d in "$DEST"/*; do
      [ -e "$d" ] || [ -L "$d" ] || continue
      [ "$(basename "$d")" != sample ] || continue
      if [ -L "$d" ]; then rm "$d"; else rm -rf "$d"; fi || BAD=1
    done
  fi
  if [ "$PHASE" != 0 ]; then
    for d in "$TMP/old"/*; do
      [ -e "$d" ] || [ -L "$d" ] || continue
      mv "$d" "$DEST/" || BAD=1
    done
    if [ -n "$BAD" ]; then echo "Alter Stand nicht vollständig zurück, er liegt in $TMP/old." >&2; exit 1; fi
    echo "Tausch fehlgeschlagen, alter Stand wiederhergestellt." >&2
  fi
  rm -rf "$TMP"
  exit "$RC"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
mkdir "$TMP/new" "$TMP/old"
python3 -I -c 'import os,sys; sys.exit(os.stat(sys.argv[1]).st_dev != os.stat(sys.argv[2]).st_dev)' "$TMP" "$DEST" \
  || { echo "build/ und $DEST müssen auf demselben Volume liegen, nichts geändert." >&2; exit 1; }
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
v = m.get('version')
if not isinstance(v, int) or isinstance(v, bool):
    sys.exit(f'Ungültige Version {v!r}')
for p in m['packs']:
    f = p['file']
    # wie isPlainFile in der App, dazu nur .json (anderes wird nicht kopiert)
    if not isinstance(f, str) or '/' in f or f.startswith('.') or not f.endswith('.json'):
        sys.exit(f'Ungültiger Dateiname {f!r}')
    json.load(open(os.path.join(os.path.dirname(sys.argv[1]), f)))
print(i)
PY
) || { echo "$m ist nicht verwendbar, nichts geändert." >&2; exit 1; }
    [ ! -e "$TMP/new/$ID" ] || { echo "Kennung $ID doppelt ($m), nichts geändert." >&2; exit 1; }
    mkdir "$TMP/new/$ID"
    cp "$SRC"/*.json "$TMP/new/$ID/"
    N=$((N + 1)); echo "$ID v$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$m") aus $SRC"
  done
fi

PHASE=1
for d in "$DEST"/*; do
  [ -e "$d" ] || [ -L "$d" ] || continue
  [ "$(basename "$d")" != sample ] || continue
  mv "$d" "$TMP/old/"   # verschiebt auch Symlinks selbst, nicht ihr Ziel
done
PHASE=2
for d in "$TMP/new"/*; do
  [ -d "$d" ] || continue
  mv "$d" "$DEST/"
done
PHASE=0
[ "$N" -gt 0 ] || echo "Keine private Quelle, die App zeigt das Beispielpaket."
