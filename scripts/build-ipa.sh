#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/GetReady.xcodeproj"
SCHEME="GetReady"
CONFIGURATION="Release"
OUTPUT_IPA=""
CLEAN_BUILD=0

usage() {
  cat <<'EOF'
Usage: scripts/build-ipa.sh [options]

Builds an unsigned iOS .ipa for SideStore (re-signed on-device).

Options:
  --scheme <name>          Xcode scheme (default: GetReady)
  --configuration <cfg>    Build configuration (default: Release)
  --output <path>          Output .ipa path (default: dist/<Scheme>-<version>-b<build>.ipa)
  --clean                  Clean temporary build directory before building
  -h, --help               Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --scheme)
      SCHEME="$2"
      shift 2
      ;;
    --configuration)
      CONFIGURATION="$2"
      shift 2
      ;;
    --output)
      OUTPUT_IPA="$2"
      shift 2
      ;;
    --clean)
      CLEAN_BUILD=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

BUILD_DIR="$ROOT_DIR/build/sidestore-symroot"
STAGE_DIR="$ROOT_DIR/build/sidestore-stage"
DIST_DIR="$ROOT_DIR/dist"

if [[ "$CLEAN_BUILD" -eq 1 ]]; then
  rm -rf "$BUILD_DIR"
fi

mkdir -p "$BUILD_DIR" "$DIST_DIR"

echo "==> Building unsigned $SCHEME ($CONFIGURATION, iphoneos)..."
xcodebuild \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "generic/platform=iOS" \
  -sdk iphoneos \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build \
  SYMROOT="$BUILD_DIR"

APP_PATH="$BUILD_DIR/${CONFIGURATION}-iphoneos/${SCHEME}.app"
INFO_PLIST="$APP_PATH/Info.plist"

if [[ ! -f "$INFO_PLIST" ]]; then
  echo "Error: Built app not found at $APP_PATH" >&2
  exit 1
fi

BUNDLE_ID="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$INFO_PLIST")"
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$INFO_PLIST")"
BUILD_VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$INFO_PLIST")"
MIN_OS="$(/usr/libexec/PlistBuddy -c "Print :MinimumOSVersion" "$INFO_PLIST")"

if [[ -z "$OUTPUT_IPA" ]]; then
  OUTPUT_IPA="$DIST_DIR/${SCHEME}-${VERSION}-b${BUILD_VERSION}.ipa"
fi

# Resolve output path relative to current working directory if not absolute
if [[ "$OUTPUT_IPA" != /* ]]; then
  OUTPUT_IPA="$(pwd)/$OUTPUT_IPA"
fi
mkdir -p "$(dirname "$OUTPUT_IPA")"

echo "==> Packaging $OUTPUT_IPA..."
rm -rf "$STAGE_DIR" "$OUTPUT_IPA"
mkdir -p "$STAGE_DIR/Payload"
cp -R "$APP_PATH" "$STAGE_DIR/Payload/"

(
  cd "$STAGE_DIR"
  zip -qry "$OUTPUT_IPA" Payload
)

# Convenience latest copy in dist/GetReady.ipa
LATEST_IPA="$DIST_DIR/${SCHEME}.ipa"
if [[ "$OUTPUT_IPA" != "$LATEST_IPA" ]]; then
  cp -f "$OUTPUT_IPA" "$LATEST_IPA"
fi

echo "==> Verifying archive layout..."
ARCHIVE_ENTRIES="$(unzip -Z1 "$OUTPUT_IPA")"
if ! printf '%s\n' "$ARCHIVE_ENTRIES" | grep -Fxq "Payload/${SCHEME}.app/Info.plist"; then
  echo "Error: Payload/${SCHEME}.app/Info.plist missing from $OUTPUT_IPA" >&2
  exit 1
fi

IPA_SIZE="$(stat -f%z "$OUTPUT_IPA")"

echo ""
echo "Build succeeded:"
echo "  IPA:              $OUTPUT_IPA"
echo "  Latest copy:      $LATEST_IPA"
echo "  Size (bytes):     $IPA_SIZE"
echo "  Bundle ID:        $BUNDLE_ID"
echo "  Version:          $VERSION"
echo "  Build version:    $BUILD_VERSION"
echo "  Min OS version:   $MIN_OS"
