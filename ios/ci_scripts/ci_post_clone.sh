#!/bin/sh
# Xcode Cloud: läuft nach dem Klonen, vor dem Archivieren.
# Installiert Flutter (feste Version wie in .gitlab-ci.yml), erzeugt die Flutter-Konfiguration
# mit Version/Build und installiert die Pods.
#
# Xcode-Cloud-Umgebungsvariablen: CI_PRIMARY_REPOSITORY_PATH, CI_BUILD_NUMBER, CI_TAG (optional)
# Anleitung: deploy/gitlab/README.md, Abschnitt "iOS mit Xcode Cloud"
set -eu

cd "$CI_PRIMARY_REPOSITORY_PATH/apps/mobile"

FLUTTER_VERSION=$(sed -nE 's/^  FLUTTER_VERSION: "([^"]+)"/\1/p' ../../.gitlab-ci.yml)
APP_VERSION=$(sed -nE 's/^version:[[:space:]]*([0-9.]+)\+?.*/\1/p' pubspec.yaml)
echo "Flutter $FLUTTER_VERSION, App $APP_VERSION, Build ${CI_BUILD_NUMBER:-?}, Tag ${CI_TAG:-–}"

# Tag muss zur pubspec-Version passen (wie release:verify in GitLab)
if [ -n "${CI_TAG:-}" ] && [ "$CI_TAG" != "v$APP_VERSION" ]; then
  echo "error: Tag $CI_TAG passt nicht zu pubspec.yaml (v$APP_VERSION)"
  exit 1
fi

step() { echo ""; echo "==> $*"; }
# CocoaPods lädt sonst bis zu 200 Pod-Beschreibungen gleichzeitig (10 s Timeout je Anfrage) –
# auf den Xcode-Cloud-Maschinen laufen dabei viele in Timeouts. Daher weniger gleichzeitig.
# Wiederholungen warten jeweils doppelt so lange (4, 8, 16, 32 s): bei 4 bleibt es unter ~1 Minute je Datei.
export COCOAPODS_CDN_MAX_CONCURRENCY=24
export COCOAPODS_CDN_MAX_NUMBER_OF_RETRIES=4
# Netzwerk zu den CocoaPods-Servern ist in Xcode Cloud manchmal langsam: bis zu 2 Versuche mit Pause
retry() { n=1; until "$@"; do [ $n -ge 2 ] && return 1; echo "Fehlgeschlagen (Versuch $n), neuer Versuch in $((n*20)) s …"; sleep $((n*20)); n=$((n+1)); done; }

step "Flutter $FLUTTER_VERSION klonen"
[ -d "$HOME/flutter" ] || git clone --quiet --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$HOME/flutter" \
  || { sleep 10; git clone --quiet --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$HOME/flutter"; }
export PATH="$HOME/flutter/bin:$PATH"
flutter --disable-analytics >/dev/null 2>&1 || true
# Firebase kommt über CocoaPods; SPM zusätzlich führt zu "redefinition of module 'FirebaseCore'"
flutter config --no-enable-swift-package-manager
step "flutter precache"
flutter precache --ios
step "flutter pub get"
flutter pub get

step "CocoaPods"
command -v pod >/dev/null 2>&1 || HOMEBREW_NO_AUTO_UPDATE=1 brew install cocoapods
pod --version

# Version/Build in Generated.xcconfig (das Vers-Widget übernimmt FLUTTER_BUILD_NUMBER)
step "flutter build ios --config-only (enthält pod install)"
retry flutter build ios --release --config-only --build-name="$APP_VERSION" --build-number="${CI_BUILD_NUMBER:-1}" \
  --dart-define=GIT_REF="${CI_BRANCH:-}@$(printf %.7s "${CI_COMMIT:-}")"

step "pod install (nur falls flutter es nicht schon erledigt hat)"
cd ios
[ -f Pods/Manifest.lock ] && cmp -s Podfile.lock Pods/Manifest.lock || retry pod install
step "fertig"
