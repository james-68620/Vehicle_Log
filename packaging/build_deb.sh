#!/usr/bin/env bash
# Builds the Linux app and packs it into a .deb for Debian.
# Run it from anywhere:  bash packaging/build_deb.sh
set -euo pipefail
cd "$(dirname "$0")/.." # the project folder

PKG="vehicle-log"
MAINTAINER="james-68620 <james-68620@users.noreply.github.com>"
HOMEPAGE="https://github.com/james-68620/Vehicle_Log"
ICON="assets/icon/icon.png" # used if it exists

fail() { echo "Error: $*" >&2; exit 1; }

for tool in flutter dpkg-deb dpkg-shlibdeps; do
  command -v "$tool" >/dev/null ||
    fail "$tool not found (for dpkg tools: sudo apt install dpkg-dev)"
done

# Read the details from the project, so there is nothing to edit here.
VERSION=$(sed -n 's/^version:[[:space:]]*\([^+[:space:]]*\).*/\1/p' pubspec.yaml)
BIN=$(sed -n 's/^set(BINARY_NAME "\(.*\)").*/\1/p' linux/CMakeLists.txt)
APP_ID=$(sed -n 's/^set(APPLICATION_ID "\(.*\)").*/\1/p' linux/CMakeLists.txt)
ARCH=$(dpkg --print-architecture)
[ -n "$VERSION" ] || fail "no version found in pubspec.yaml"
[ -n "$BIN" ] || fail "no BINARY_NAME found in linux/CMakeLists.txt"

case "$ARCH" in
  amd64) FLUTTER_ARCH=x64 ;;
  arm64) FLUTTER_ARCH=arm64 ;;
  *) fail "unsupported processor type: $ARCH" ;;
esac

echo "Building $PKG $VERSION ($ARCH)..."
flutter build linux --release
BUNDLE="build/linux/$FLUTTER_ARCH/release/bundle"
[ -x "$BUNDLE/$BIN" ] || fail "$BUNDLE/$BIN is missing"

# Lay the files out the way they will be installed.
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
ROOT="$WORK/root"
APP="$ROOT/usr/lib/$PKG"
mkdir -p "$APP" "$ROOT/usr/bin" "$ROOT/usr/share/applications" "$ROOT/DEBIAN"
cp -r "$BUNDLE/." "$APP/"
ln -s "../lib/$PKG/$BIN" "$ROOT/usr/bin/$PKG"

ICON_NAME="applications-utilities" # a standard icon until the app has its own
if [ -f "$ICON" ]; then
  install -Dm644 "$ICON" "$ROOT/usr/share/pixmaps/$PKG.png"
  ICON_NAME="$PKG"
fi

cat > "$ROOT/usr/share/applications/$PKG.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Vehicle Log
Comment=Track fuel, mileage and maintenance
Exec=$PKG
Icon=$ICON_NAME
Terminal=false
Categories=Utility;
StartupWMClass=$APP_ID
EOF

# Work out which system packages the app needs.
mkdir -p "$WORK/debian"
printf 'Source: %s\n\nPackage: %s\nArchitecture: any\n' "$PKG" "$PKG" \
  > "$WORK/debian/control"
mapfile -t BINARIES < <(find "$APP" -type f \( -name '*.so*' -o -name "$BIN" \) \
  ! -name 'libapp.so')
DEPENDS=$(cd "$WORK" && dpkg-shlibdeps -O --ignore-missing-info \
  -l"$APP/lib" "${BINARIES[@]}" 2>"$WORK/shlibs.log" |
  sed -n 's/^shlibs:Depends=//p') || { cat "$WORK/shlibs.log" >&2; exit 1; }
[ -n "$DEPENDS" ] || fail "could not work out the needed packages"
DEPENDS="$DEPENDS, xdg-utils" # opens PDFs and web pages

# SQLite is loaded while running, so the check above can't see it. Unless the
# build includes its own copy, ask for the package that provides libsqlite3.so.
if ! find "$APP" -name '*sqlite3.so*' | grep -q .; then
  DEPENDS="$DEPENDS, libsqlite3-dev"
fi

cat > "$ROOT/DEBIAN/control" <<EOF
Package: $PKG
Version: $VERSION
Section: utils
Priority: optional
Architecture: $ARCH
Installed-Size: $(du -sk "$ROOT/usr" | cut -f1)
Maintainer: $MAINTAINER
Homepage: $HOMEPAGE
Depends: $DEPENDS
Suggests: gnome-keyring
Description: Track fuel, mileage and vehicle maintenance
 Keeps fuel, mileage and service history for your vehicles, with reminders
 and optional syncing through your own shared folder.
EOF

chmod -R u=rwX,go=rX "$ROOT"
OUT="${PKG}_${VERSION}_${ARCH}.deb"
dpkg-deb --build --root-owner-group "$ROOT" "$OUT"
echo
echo "Done. Install it with:  sudo apt install ./$OUT"
