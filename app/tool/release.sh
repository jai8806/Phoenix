#!/bin/bash
# Release Phoenix: build the website and the Android APK, publish both to
# phoenix-rvce.vercel.app. Installed apps see the new version and offer
# a one-tap update.
#   tool/release.sh "What changed, in one line"
# Before running: bump `version:` in pubspec.yaml and lib/core/config/app_version.dart.
set -euo pipefail
cd "$(dirname "$0")/.."
NOTES="${1:-Fixes and improvements}"
VER=$(grep '^version:' pubspec.yaml | sed 's/version: //')
NAME=${VER%%+*}; BUILD=${VER##*+}
D="--dart-define=SUPABASE_URL=https://oketiuvzkfqpacsztflk.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_IvoYHe54geUfL3yconD8Kw_qE8RkIID"
flutter test
flutter build apk --release --target-platform android-arm64 $D
cp build/app/outputs/flutter-apk/app-release.apk "Phoenix-v$NAME-android-arm64.apk"
flutter build web --release --no-web-resources-cdn $D
mkdir -p build/web/app
cp build/app/outputs/flutter-apk/app-release.apk build/web/app/Phoenix.apk
python3 - "$NAME" "$BUILD" "$NOTES" > build/web/app/version.json <<'PY'
import json, sys
print(json.dumps({"version": sys.argv[1], "build": int(sys.argv[2]), "apk": "Phoenix.apk", "notes": sys.argv[3]}))
PY
python3 tool/deploy_web.py build/web
echo "Released Phoenix $NAME (build $BUILD)"
