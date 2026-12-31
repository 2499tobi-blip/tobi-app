#!/usr/bin/env bash
set -euo pipefail

flutter_version="3.44.0"
flutter_root="${FLUTTER_ROOT:-${RENDER_TEMP_DIR:-/tmp}/flutter-sdk-${flutter_version}}"

if [[ ! -x "${flutter_root}/bin/flutter" ]]; then
  archive_url="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${flutter_version}-stable.tar.xz"
  mkdir -p "${flutter_root}"
  curl --fail --location --retry 3 "${archive_url}" \
    | tar -xJ --strip-components=1 -C "${flutter_root}"
fi

export PATH="${flutter_root}/bin:${PATH}"
flutter --version
flutter pub get --enforce-lockfile
flutter build web --release --no-web-resources-cdn --no-wasm-dry-run --pwa-strategy=none \
  --dart-define=TOBI_API_BASE_URL=https://tobi-api-0m9s.onrender.com
