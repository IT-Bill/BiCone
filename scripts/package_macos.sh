#!/usr/bin/env bash
# Run after "flutter build macos --release" on a macOS runner.
set -euo pipefail

version="${1:?Expected release version}"
app="build/macos/Build/Products/Release/BiCone.app"
plist="$app/Contents/Info.plist"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")" = "$version"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")" = cn.itbill.bicone
test -x "$app/Contents/MacOS/BiCone"

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
codesign --verify --deep --strict --verbose=2 "$app"
# Request plist output explicitly. Newer codesign prints a text summary by default.
if ! codesign -d --entitlements - --xml "$app" > "$stage/entitlements.plist" ||
   ! plutil -lint -s "$stage/entitlements.plist"; then
  codesign -d --entitlements :- "$app" > "$stage/entitlements.plist"
fi
for key in app-sandbox network.client files.user-selected.read-write files.bookmarks.app-scope; do
  test "$(/usr/libexec/PlistBuddy -c "Print :com.apple.security.$key" "$stage/entitlements.plist")" = true
done

# An app with a thin plug-in can launch on only one of the two architectures.
while IFS= read -r -d '' binary; do
  if file -b "$binary" | grep -q 'Mach-O'; then
    echo "$binary: $(lipo -archs "$binary")"
    lipo "$binary" -verify_arch arm64 x86_64
  fi
done < <(find "$app/Contents" -type f \( -perm -111 -o -name "*.dylib" -o -path "*/Versions/*/*" \) ! -path "*/Resources/*" -print0)
lipo "$app/Contents/MacOS/BiCone" -verify_arch arm64 x86_64
lipo "$app/Contents/Frameworks/App.framework/App" -verify_arch arm64 x86_64

mkdir "$stage/image"
ditto "$app" "$stage/image/BiCone.app"
ln -s /Applications "$stage/image/Applications"
dmg="BiCone-$version-macos-universal.dmg"
hdiutil create -quiet -volname "BiCone $version" -srcfolder "$stage/image" -format UDZO -fs HFS+ -ov "$dmg"
hdiutil verify "$dmg"
mkdir "$stage/mount"
hdiutil attach -nobrowse -readonly -mountpoint "$stage/mount" "$dmg"
trap 'hdiutil detach "$stage/mount" || exit 1; rm -rf "$stage"' EXIT
codesign --verify --deep --strict "$stage/mount/BiCone.app"
test "$(readlink "$stage/mount/Applications")" = /Applications
shasum -a 256 "$dmg"
