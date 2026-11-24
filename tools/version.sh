#!/bin/sh
# App-Versionierung (SemVer) für Packet Loss.
#   tools/version.sh show                  aktuelle Version und Build
#   tools/version.sh bump patch|minor|major
#     setzt MARKETING_VERSION, erhöht CURRENT_PROJECT_VERSION und macht aus dem Abschnitt
#     „Unveröffentlicht“ im CHANGELOG die neue Version. Läuft auf einem Branch, nicht auf main.
#     Nach dem Merge des Pull Requests legt der Workflow „Release“ Tag und GitHub-Release an.
set -eu
cd "$(dirname "$0")/.."
PBX=Kernel.xcodeproj/project.pbxproj
current() { grep -m1 'MARKETING_VERSION = ' "$PBX" | sed 's/.*= \(.*\);/\1/'; }
build()   { grep -m1 'CURRENT_PROJECT_VERSION = ' "$PBX" | sed 's/.*= \(.*\);/\1/'; }

case "${1:-show}" in
  show) echo "$(current) ($(build))" ;;
  bump)
    part="${2:-}"
    [ "$(git branch --show-current)" = "main" ] && { echo "Nicht auf main: erst einen Branch anlegen (git switch -c release/…)." >&2; exit 1; }
    grep -q '^## \[Unveröffentlicht\]' CHANGELOG.md || { echo "CHANGELOG.md braucht einen Abschnitt „## [Unveröffentlicht]“." >&2; exit 1; }
    # Der Abschnitt wird zu den Release-Notizen und darf nicht leer sein
    awk '/^## \[Unveröffentlicht\]/{f=1;next} /^## \[/{f=0} f' CHANGELOG.md | grep -q "[^[:space:]]" \
      || { echo "„Unveröffentlicht“ im CHANGELOG ist leer. Erst Einträge ergänzen." >&2; exit 1; }
    # Ausgangspunkt ist die zuletzt veröffentlichte Version (höchstes Tag, auch von main).
    git fetch -q --tags origin 2>/dev/null || echo "Hinweis: Tags konnten nicht geholt werden, prüfe lokal." >&2
    last=$(git tag -l 'v*' --sort=-v:refname | head -1); last=${last#v}
    if [ -n "$last" ] && [ "$(current)" != "$last" ]; then
      if [ "$(printf '%s\n%s\n' "$last" "$(current)" | sort -V | tail -1)" = "$(current)" ]; then
        echo "Version $(current) ist in diesem Branch schon gesetzt (veröffentlicht: $last). Nicht nochmal erhöhen." >&2
      else
        echo "Branch ist hinter main: veröffentlicht ist schon $last, hier steht $(current). Erst auf main rebasen." >&2
      fi
      exit 1
    fi
    IFS=. read -r MA MI PA <<V
$(current)
V
    case "$part" in
      major) MA=$((MA + 1)); MI=0; PA=0 ;;
      minor) MI=$((MI + 1)); PA=0 ;;
      patch) PA=$((PA + 1)) ;;
      *) echo "bump braucht patch, minor oder major" >&2; exit 1 ;;
    esac
    NEW="$MA.$MI.$PA"; B=$(( $(build) + 1 )); TODAY=$(date +%Y-%m-%d)
    sed -i '' "s/MARKETING_VERSION = [0-9.]*;/MARKETING_VERSION = $NEW;/; s/CURRENT_PROJECT_VERSION = [0-9]*;/CURRENT_PROJECT_VERSION = $B;/" "$PBX"
    # Unveröffentlicht → neue Version, darüber ein leerer Abschnitt für die nächste
    awk -v v="$NEW" -v d="$TODAY" '
      /^## \[Unveröffentlicht\]/ && !done { print; print ""; print "## [" v "] – " d; done=1; next } { print }' CHANGELOG.md > CHANGELOG.tmp && mv CHANGELOG.tmp CHANGELOG.md
    echo "Version $NEW (Build $B) gesetzt. Committen, pushen und PR öffnen:"
    echo "  git commit -am \"chore(release): v$NEW\" && git push -u origin HEAD && gh pr create --fill"
    ;;
  *) echo "Aufruf: tools/version.sh show | bump patch|minor|major" >&2; exit 1 ;;
esac
