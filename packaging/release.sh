#!/usr/bin/env bash
# Builds the APK and .deb and publishes them as a GitHub release.
#
# The release is always named after the version in pubspec.yaml, because the
# app compares the two to know if there is an update.
#
#   1. Raise BOTH numbers in pubspec.yaml, e.g. 0.4.0+5 -> 0.4.1+6
#   2. Commit and push
#   3. bash packaging/release.sh "What is new in this version"
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "Error: $*" >&2; exit 1; }

NOTES="${1:-}"
[ -n "$NOTES" ] || fail 'add the release notes: bash packaging/release.sh "What is new"'
command -v gh >/dev/null || fail "gh not found (sudo apt install gh, then gh auth login)"

read_version() { sed -n 's/^version:[[:space:]]*\([^[:space:]]*\).*/\1/p'; }
FULL=$(read_version < pubspec.yaml)
[[ "$FULL" =~ ^[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+$ ]] ||
  fail "the version in pubspec.yaml should look like 0.4.0+5, not '$FULL'"
VERSION="${FULL%+*}"
BUILD="${FULL#*+}"
TAG="v$VERSION"

# Check everything first, so nothing is half published.
git fetch -q --tags origin
[ "$(git branch --show-current)" = "main" ] || fail "switch to the main branch first"
[ -z "$(git status --porcelain)" ] || fail "commit your changes first (see git status)"
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] ||
  fail "this is not the same as GitHub: git push (or git pull) first"
! git rev-parse -q --verify "refs/tags/$TAG" >/dev/null ||
  fail "$TAG already exists: raise the version in pubspec.yaml"

LAST=$(git tag --list 'v*' --sort=-v:refname | head -n 1)
if [ -n "$LAST" ]; then
  LAST_FULL=$(git show "$LAST:pubspec.yaml" | read_version)
  [ "$(printf '%s\n' "$LAST" "$TAG" | sort -V | tail -n 1)" = "$TAG" ] ||
    fail "$TAG is lower than the last release, $LAST"
  [ "$BUILD" -gt "${LAST_FULL#*+}" ] ||
    fail "the number after the + must be higher than ${LAST_FULL#*+}"
fi

APK="vehicle-log-$VERSION.apk"
DEB="vehicle-log_${VERSION}_$(dpkg --print-architecture).deb"
flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk "$APK"
bash packaging/build_deb.sh
[ -f "$DEB" ] || fail "$DEB was not created"
sha256sum "$APK" "$DEB" > SHA256SUMS

echo
echo "Ready to publish $TAG. Install and test these two files first:"
echo "  $APK"
echo "  $DEB"
read -r -p "Publish now? Type yes: " ANSWER
[ "$ANSWER" = "yes" ] || { rm -f SHA256SUMS; echo "Not published."; exit 0; }

git tag "$TAG"
git push origin "$TAG"
gh release create "$TAG" "$APK" "$DEB" SHA256SUMS \
  --verify-tag --title "Vehicle Log $VERSION" --notes "$NOTES"
rm -f SHA256SUMS
