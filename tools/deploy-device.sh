#!/bin/sh
# Baut Packet Loss und installiert die App auf einem gekoppelten iPhone oder iPad.
#
#   tools/deploy-device.sh                 das gekoppelte Gerät, Debug-Build, App danach starten
#   tools/deploy-device.sh --list          gekoppelte Geräte anzeigen
#   tools/deploy-device.sh --device NAME   bestimmtes Gerät (Name oder UDID)
#   tools/deploy-device.sh --release       Release-Build statt Debug
#   tools/deploy-device.sh --no-launch     nur installieren
#
# Signatur: Das Team kommt aus PACKETLOSS_TEAM_ID, sonst das einzige in Xcode angemeldete Team.
# Mit einem kostenlosen Personal Team sind iCloud und Push nicht erlaubt. Das Skript signiert dann
# ohne diese Berechtigungen; die App speichert nur lokal (kein Sync). Bundle-IDs müssen bei
# Personal Teams eindeutig sein, daher hängt das Skript dort die Team-ID an (PACKETLOSS_BUNDLE_ID überschreibt).
#
# Voraussetzungen am iPhone (einmalig):
#   - Entwicklermodus an: Einstellungen > Datenschutz & Sicherheit > Entwicklermodus
#   - Mac vertrauen, wenn das iPhone fragt
#   - Personal Team: nach der ersten Installation Einstellungen > Allgemein > VPN & Geräteverwaltung > Entwickler-App vertrauen
#   - Apps eines Personal Teams laufen 7 Tage, danach das Skript erneut ausführen
set -eu
cd "$(dirname "$0")/.."

CONFIG=Debug; LAUNCH=1; DEVICE=""; LIST=0
while [ $# -gt 0 ]; do
  case "$1" in
    --list) LIST=1 ;;
    --device)
      [ $# -ge 2 ] && [ -n "$2" ] || { echo "--device braucht einen Namen oder eine UDID" >&2; exit 2; }
      DEVICE="$2"; shift ;;
    --release) CONFIG=Release ;;
    --no-launch) LAUNCH=0 ;;
    -h|--help) sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unbekannte Option: $1 (siehe --help)" >&2; exit 2 ;;
  esac
  shift
done

say() { printf '\033[1m→ %s\033[0m\n' "$*"; }
die() { printf '\033[31m✗ %s\033[0m\n' "$*" >&2; exit 1; }

# --- Gerät finden (nur echte Geräte, keine Simulatoren)
JSON=$(mktemp); trap 'rm -f "$JSON"' EXIT
xcrun devicectl list devices --json-output "$JSON" >/dev/null 2>&1 || die "devicectl nicht verfügbar. Ist Xcode 15 oder neuer installiert?"
# Gibt gekoppelte echte Geräte aus, eine Zeile je Gerät: UDID, Kennung, Name.
# Nicht nach tunnelState filtern: ein gekoppeltes iPhone meldet dort im Ruhezustand "disconnected".
FOUND=$(python3 -I - "$JSON" "$DEVICE" <<'PY'
import json, sys, unicodedata
norm = lambda t: unicodedata.normalize('NFC', t or '').casefold()
data = json.load(open(sys.argv[1]))
want = norm(sys.argv[2])
for d in data.get('result', {}).get('devices', []):
    hw, props, conn = (d.get(k, {}) for k in ('hardwareProperties', 'deviceProperties', 'connectionProperties'))
    if hw.get('reality') != 'physical' or hw.get('platform') not in ('iOS', 'iPadOS') or conn.get('pairingState') != 'paired':
        continue
    name, udid, ident = props.get('name', '?'), hw.get('udid', ''), d.get('identifier', '')
    if want and want not in (norm(name), norm(udid), norm(ident)):
        continue
    print(f"{udid}\t{ident}\t{name}")
PY
) || die "Geräteliste nicht lesbar."
COUNT=$(printf '%s' "$FOUND" | grep -c . || true)
if [ "$LIST" = 1 ]; then
  [ "$COUNT" -gt 0 ] || die "Kein gekoppeltes Gerät gefunden."
  printf '%s\n' "$FOUND" | awk -F'\t' '{ print $3 "  " $1 }'; exit 0
fi
[ "$COUNT" -gt 0 ] || die "Kein gekoppeltes iPhone oder iPad gefunden (gesucht: ${DEVICE:-alle}). Verbinden, entsperren und „Vertrauen“ tippen. Liste: tools/deploy-device.sh --list"
if [ "$COUNT" -gt 1 ]; then
  printf '%s\n' "$FOUND" | awk -F'\t' '{ print "  " $3 "  " $1 }' >&2
  die "Mehrere Geräte gefunden. Bitte mit --device wählen."
fi
LINE="$FOUND"
UDID=$(printf '%s' "$LINE" | cut -f1); DEVID=$(printf '%s' "$LINE" | cut -f2); NAME=$(printf '%s' "$LINE" | cut -f3)
say "Gerät: $NAME ($UDID)"

# --- Team und Signatur
TEAM="${PACKETLOSS_TEAM_ID:-}"
PERSONAL=0
TEAMS=$(defaults read com.apple.dt.Xcode IDEProvisioningTeamByIdentifier 2>/dev/null || true)
IDS=$(printf '%s\n' "$TEAMS" | sed -n 's/.*teamID = "\{0,1\}\([A-Z0-9]*\)"\{0,1\};.*/\1/p' | sort -u)
if [ -z "$TEAM" ]; then
  [ "$(printf '%s' "$IDS" | grep -c . || true)" -le 1 ] \
    || die "Mehrere Teams in Xcode: $(echo $IDS). Bitte PACKETLOSS_TEAM_ID setzen."
  TEAM="$IDS"
fi
[ -n "$TEAM" ] || die "Kein Signing-Team gefunden. In Xcode unter Einstellungen > Accounts mit der Apple-ID anmelden oder PACKETLOSS_TEAM_ID setzen."
# Jedes Team ist ein { … }-Block; nur der eigene Block darf über „Personal Team“ entscheiden.
KIND=$(printf '%s\n' "$TEAMS" | awk -v id="$TEAM" '
  /\{/ { free=0; hit=0 }
  /isFreeProvisioningTeam = 1;/ { free=1 }
  $0 ~ "teamID = \"?" id "\"?;" { hit=1 }
  /\}/ && hit { print free ? "personal" : "paid"; exit }')
case "$KIND" in
  personal) PERSONAL=1 ;;
  paid) ;;
  *) echo "Warnung: Team $TEAM ist in Xcode nicht bekannt, signiere wie mit einem bezahlten Team." >&2 ;;
esac

BUNDLE="${PACKETLOSS_BUNDLE_ID:-}"
EXTRA=""
if [ "$PERSONAL" = 1 ]; then
  say "Team $TEAM (Personal Team): ohne iCloud-Sync und Push, nur lokale Speicherung"
  BUNDLE="${BUNDLE:-de.knappe.kernel.$(echo "$TEAM" | tr 'A-Z' 'a-z')}"
  ENT=build/Kernel-personal.entitlements
  mkdir -p build
  cat > "$ENT" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict/></plist>
EOF
  EXTRA="CODE_SIGN_ENTITLEMENTS=$ENT"
else
  say "Team $TEAM"
fi
BUNDLE="${BUNDLE:-de.knappe.kernel}"

# --- Private Inhalte einsammeln, falls vorhanden
if [ -d content-sources ]; then
  say "Inhalte aus content-sources"
  tools/sync-content.sh || die "Inhalte konnten nicht übernommen werden."
fi

# --- Bauen
say "Baue $CONFIG für $NAME …"
LOG=build/deploy-build.log; mkdir -p build
# shellcheck disable=SC2086
if ! xcodebuild -project Kernel.xcodeproj -scheme Kernel -configuration "$CONFIG" \
     -destination "id=$UDID" -derivedDataPath build/device -allowProvisioningUpdates \
     DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE" $EXTRA \
     build > "$LOG" 2>&1; then
  grep -E "error:|requires a provisioning profile|No Accounts|not registered" "$LOG" | sort -u | head -15 >&2
  die "Build fehlgeschlagen. Vollständiges Log: $LOG"
fi
APP="build/device/Build/Products/$CONFIG-iphoneos/Kernel.app"
[ -d "$APP" ] || die "App nicht gefunden: $APP"

# --- Installieren und starten
say "Installiere auf $NAME …"
xcrun devicectl device install app --device "$DEVID" "$APP" >/dev/null \
  || die "Installation fehlgeschlagen. Ist das iPhone entsperrt und der Entwicklermodus an?"
STATE="installiert"
if [ "$LAUNCH" = 1 ]; then
  say "Starte Packet Loss …"
  if xcrun devicectl device process launch --device "$DEVID" "$BUNDLE" >/dev/null; then
    STATE="installiert und gestartet"
  else
    STATE="installiert, aber nicht gestartet"
    [ "$PERSONAL" = 0 ] || echo "Beim ersten Mal dem Entwickler vertrauen: Einstellungen > Allgemein > VPN & Geräteverwaltung. Oder das iPhone entsperren." >&2
  fi
fi
say "Packet Loss ($(tools/version.sh show)) auf ${NAME}: ${STATE}."
