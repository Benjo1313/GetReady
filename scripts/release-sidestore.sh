#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INFO_PLIST_SRC="$ROOT_DIR/GetReady/Info.plist"
SOURCE_JSON="$ROOT_DIR/source.json"

REPO="${SIDESTORE_REPO:-Benjo1313/GetReady}"
BRANCH="${SIDESTORE_BRANCH:-main}"
APP_NAME="Get Ready"
DEVELOPER_NAME="Ben Kaul"
FEED_NAME="Get Ready Private Feed"
FEED_IDENTIFIER="com.benkaul.getready.source"

NEW_VERSION=""
NEW_BUILD=""
BUMP_BUILD=0
NOTES="SideStore build."
PUBLISH=0
COMMIT_SOURCE=0
CLEAN_BUILD=0

usage() {
  cat <<'EOF'
Usage: scripts/release-sidestore.sh [options]

Builds an unsigned GetReady .ipa, updates source.json, and optionally publishes
the GitHub Release and pushes source.json for SideStore OTA updates.

Options:
  --version <X.Y.Z>    Set CFBundleShortVersionString in GetReady/Info.plist before building
  --build <N>          Set CFBundleVersion in GetReady/Info.plist before building
  --bump-build         Increment CFBundleVersion by 1 before building
  --notes <text>       Release notes shown in SideStore Updates tab
  --publish            Create/update the GitHub Release and upload the .ipa via gh
  --commit-source      Stage ONLY source.json (and Info.plist if modified), commit, and push
  --clean              Pass --clean to scripts/build-ipa.sh
  -h, --help           Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version)
      NEW_VERSION="$2"
      shift 2
      ;;
    --build)
      NEW_BUILD="$2"
      shift 2
      ;;
    --bump-build)
      BUMP_BUILD=1
      shift
      ;;
    --notes)
      NOTES="$2"
      shift 2
      ;;
    --publish)
      PUBLISH=1
      shift
      ;;
    --commit-source)
      COMMIT_SOURCE=1
      shift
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

INFO_PLIST_MODIFIED=0

if [[ -n "$NEW_VERSION" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $NEW_VERSION" "$INFO_PLIST_SRC"
  INFO_PLIST_MODIFIED=1
fi

if [[ "$BUMP_BUILD" -eq 1 && -n "$NEW_BUILD" ]]; then
  echo "Error: Use either --build or --bump-build, not both." >&2
  exit 1
fi

if [[ "$BUMP_BUILD" -eq 1 ]]; then
  CURRENT_BUILD="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$INFO_PLIST_SRC")"
  if [[ ! "$CURRENT_BUILD" =~ ^[0-9]+$ ]]; then
    echo "Error: Current CFBundleVersion '$CURRENT_BUILD' is not an integer; pass --build <N>." >&2
    exit 1
  fi
  NEW_BUILD="$((CURRENT_BUILD + 1))"
fi

if [[ -n "$NEW_BUILD" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $NEW_BUILD" "$INFO_PLIST_SRC"
  INFO_PLIST_MODIFIED=1
fi

if [[ "$CLEAN_BUILD" -eq 1 ]]; then
  "$ROOT_DIR/scripts/build-ipa.sh" --clean
else
  "$ROOT_DIR/scripts/build-ipa.sh"
fi

BUILT_PLIST="$ROOT_DIR/build/sidestore-symroot/Release-iphoneos/GetReady.app/Info.plist"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$BUILT_PLIST")"
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$BUILT_PLIST")"
BUILD_VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$BUILT_PLIST")"
MIN_OS="$(/usr/libexec/PlistBuddy -c "Print :MinimumOSVersion" "$BUILT_PLIST")"

ASSET_NAME="GetReady-${VERSION}-b${BUILD_VERSION}.ipa"
IPA_PATH="$ROOT_DIR/dist/$ASSET_NAME"
IPA_SIZE="$(stat -f%z "$IPA_PATH")"
TAG="v${VERSION}-b${BUILD_VERSION}"
RELEASE_DATE="$(date +%Y-%m-%d)"
SOURCE_URL="https://raw.githubusercontent.com/${REPO}/${BRANCH}/source.json"
ICON_URL="https://raw.githubusercontent.com/${REPO}/${BRANCH}/assets/sidestore-icon.png"
DOWNLOAD_URL="https://github.com/${REPO}/releases/download/${TAG}/${ASSET_NAME}"

echo "==> Updating $SOURCE_JSON..."
python3 - "$SOURCE_JSON" "$FEED_NAME" "$FEED_IDENTIFIER" "$SOURCE_URL" "$ICON_URL" "$APP_NAME" "$BUNDLE_ID" "$DEVELOPER_NAME" "$VERSION" "$BUILD_VERSION" "$RELEASE_DATE" "$NOTES" "$DOWNLOAD_URL" "$IPA_SIZE" "$MIN_OS" <<'PY'
import json
import os
import sys

(
    source_path,
    feed_name,
    feed_id,
    source_url,
    icon_url,
    app_name,
    bundle_id,
    developer_name,
    version,
    build_version,
    release_date,
    notes,
    download_url,
    size_str,
    min_os,
) = sys.argv[1:]

size = int(size_str)

if os.path.exists(source_path):
    with open(source_path, "r", encoding="utf-8") as f:
        data = json.load(f)
else:
    data = {
        "name": feed_name,
        "identifier": feed_id,
        "sourceURL": source_url,
        "iconURL": icon_url,
        "subtitle": "Self-hosted SideStore OTA feed for Get Ready",
        "apps": [],
        "news": [],
    }

data["name"] = data.get("name") or feed_name
data["identifier"] = data.get("identifier") or feed_id
data["sourceURL"] = source_url
data["iconURL"] = data.get("iconURL") or icon_url
data.setdefault("apps", [])
data.setdefault("news", [])

new_entry = {
    "version": version,
    "buildVersion": build_version,
    "date": release_date,
    "localizedDescription": notes,
    "downloadURL": download_url,
    "size": size,
    "minOSVersion": min_os,
}

app = next((a for a in data["apps"] if a.get("bundleIdentifier") == bundle_id), None)
if app is None:
    app = {
        "name": app_name,
        "bundleIdentifier": bundle_id,
        "developerName": developer_name,
        "subtitle": "Personal routines and countdown schedules",
        "localizedDescription": "Build and run personal Get Ready timelines with native alarms and schedule buffers.",
        "iconURL": icon_url,
        "tintColor": "#218F9E",
        "screenshotURLs": [],
        "versions": [],
    }
    data["apps"].insert(0, app)

# SideStore requires iconURL and top-level version/download metadata alongside versions[]
app["iconURL"] = app.get("iconURL") or icon_url
app["tintColor"] = app.get("tintColor") or "#218F9E"
app.setdefault("screenshotURLs", [])
app["version"] = version
app["versionDate"] = release_date
app["versionDescription"] = notes
app["downloadURL"] = download_url
app["size"] = size

existing_versions = [
    v
    for v in app.get("versions", [])
    if not (v.get("version") == version and str(v.get("buildVersion", "")) == str(build_version))
]
app["versions"] = [new_entry] + existing_versions

with open(source_path, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
PY

if [[ "$PUBLISH" -eq 1 ]]; then
  echo "==> Publishing GitHub Release $TAG to $REPO..."
  if gh release view "$TAG" -R "$REPO" >/dev/null 2>&1; then
    gh release upload "$TAG" "$IPA_PATH" -R "$REPO" --clobber
    gh release edit "$TAG" -R "$REPO" --title "Get Ready $VERSION (build $BUILD_VERSION)" --notes "$NOTES"
  else
    gh release create "$TAG" "$IPA_PATH" \
      -R "$REPO" \
      --title "Get Ready $VERSION (build $BUILD_VERSION)" \
      --notes "$NOTES"
  fi
fi

if [[ "$COMMIT_SOURCE" -eq 1 ]]; then
  echo "==> Committing and pushing source.json..."
  cd "$ROOT_DIR"
  FILES_TO_STAGE=("source.json")
  if [[ "$INFO_PLIST_MODIFIED" -eq 1 ]]; then
    FILES_TO_STAGE+=("GetReady/Info.plist")
  fi
  git add "${FILES_TO_STAGE[@]}"
  if ! git diff --cached --quiet; then
    git commit -m "chore(sidestore): release Get Ready ${VERSION} (build ${BUILD_VERSION})"
    git push origin "$BRANCH"
  else
    echo "No staged changes to commit."
  fi
fi

echo ""
echo "SideStore release ready:"
echo "  Tag:          $TAG"
echo "  IPA:          $IPA_PATH ($IPA_SIZE bytes)"
echo "  Download URL: $DOWNLOAD_URL"
echo "  Source URL:   $SOURCE_URL"
if [[ "$PUBLISH" -eq 0 ]]; then
  echo ""
  echo "Note: Run with --publish (and optionally --commit-source) to upload the GitHub Release and push source.json."
fi
