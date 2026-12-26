#!/usr/bin/env bash
#
# The native iOS SDK ships inside this package (ios/Frameworks/LinkTrailSDK.xcframework), because
# CocoaPods trunk accepts no new versions since 2 December 2026. It is a copy of the framework at
# the release tag of https://github.com/linktrail-io/ios-sdk; never edit it by hand.
#
#   bash scripts/update-ios-sdk.sh X.Y.Z    replace the bundled framework with that release
#   bash scripts/update-ios-sdk.sh --check  fail unless it is identical to the release it claims to be
set -euo pipefail

REPO="https://github.com/linktrail-io/ios-sdk.git"
DIR="$(cd "$(dirname "$0")/.." && pwd)/ios/Frameworks"
NAME="LinkTrailSDK.xcframework"
VERSION_FILE="$DIR/LinkTrailSDK.version"

[ $# -eq 1 ] || { echo "usage: $0 X.Y.Z | --check" >&2; exit 2; }
if [ "$1" = --check ]; then version="$(tr -d '[:space:]' < "$VERSION_FILE")"; else version="$1"; fi
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "ERROR: '$version' is not X.Y.Z" >&2; exit 2; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
git -c advice.detachedHead=false clone -q --depth 1 --branch "$version" "$REPO" "$tmp/sdk"

if [ "$1" = --check ]; then
  diff -r "$tmp/sdk/$NAME" "$DIR/$NAME" || { echo "ERROR: $NAME differs from ios-sdk $version" >&2; exit 1; }
  echo "OK: the bundled $NAME is ios-sdk $version"
else
  mkdir -p "$DIR"
  rm -rf "${DIR:?}/$NAME"
  cp -R "$tmp/sdk/$NAME" "$DIR/$NAME"
  echo "$version" > "$VERSION_FILE"
  echo "Bundled ios-sdk $version"
fi
