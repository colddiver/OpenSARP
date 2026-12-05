#!/bin/zsh
# Archive OpenSARP and upload it to App Store Connect.
#
# Usage: tools/release-build.sh <version>      e.g. tools/release-build.sh 1.2.0
#
# Required environment:
#   ASC_KEY_ID      App Store Connect API key ID
#   ASC_ISSUER_ID   App Store Connect issuer ID
#   ASC_KEY_PATH    path to the AuthKey_<id>.p8 file
# Optional:
#   BUILD_NUMBER    defaults to the commit count of HEAD
#   SKIP_UPLOAD=1   archive and export locally without uploading
#
# Runs from the release workflow (.gitea/workflows/release.yml) and can be
# run by hand on a Mac with Xcode.

set -euo pipefail

VERSION="${1:-}"
if [[ ! "$VERSION" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]]; then
  echo "error: version must look like 1.2.0 (got '${VERSION}')" >&2
  exit 1
fi

: "${ASC_KEY_ID:?ASC_KEY_ID is not set}"
: "${ASC_ISSUER_ID:?ASC_ISSUER_ID is not set}"
: "${ASC_KEY_PATH:?ASC_KEY_PATH is not set}"
[[ -f "$ASC_KEY_PATH" ]] || { echo "error: no key file at $ASC_KEY_PATH" >&2; exit 1; }

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD)}"
OUT_DIR="$REPO_ROOT/build/release/$VERSION-$BUILD_NUMBER"
ARCHIVE="$OUT_DIR/OpenSARP.xcarchive"

EXPORT_OPTIONS="$REPO_ROOT/tools/ExportOptions.plist"
if [[ "${SKIP_UPLOAD:-0}" == "1" ]]; then
  EXPORT_OPTIONS="$OUT_DIR/ExportOptions.plist"
  mkdir -p "$OUT_DIR"
  sed 's|<string>upload</string>|<string>export</string>|' "$REPO_ROOT/tools/ExportOptions.plist" > "$EXPORT_OPTIONS"
fi

AUTH=(
  -allowProvisioningUpdates
  -authenticationKeyPath "$ASC_KEY_PATH"
  -authenticationKeyID "$ASC_KEY_ID"
  -authenticationKeyIssuerID "$ASC_ISSUER_ID"
)

echo "==> OpenSARP $VERSION ($BUILD_NUMBER)"
rm -rf "$ARCHIVE"
mkdir -p "$OUT_DIR"

echo "==> Archiving"
xcodebuild archive \
  -project "OpenSARP.xcodeproj" \
  -scheme "OpenSARP" \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  "${AUTH[@]}" \
  MARKETING_VERSION="$VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER"

if [[ "${SKIP_UPLOAD:-0}" == "1" ]]; then
  echo "==> Exporting (no upload)"
else
  echo "==> Exporting and uploading to App Store Connect"
fi
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$EXPORT_OPTIONS" \
  -exportPath "$OUT_DIR/export" \
  "${AUTH[@]}"

echo "==> Done: OpenSARP $VERSION ($BUILD_NUMBER)"
