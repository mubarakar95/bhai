#!/usr/bin/env bash
# Builds the desktop web app into build/web on a machine without Flutter, such as
# Cloudflare Pages. See docs/web-app.md.
set -euo pipefail
cd "$(dirname "$0")/.."

FLUTTER_VERSION=3.50.4

if ! command -v flutter >/dev/null; then
  sdk="$(mktemp -d)/flutter"
  git clone --quiet --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$sdk"
  export PATH="$sdk/bin:$PATH"
fi

flutter --version
flutter pub get
flutter build web --release -t lib/main_web.dart
