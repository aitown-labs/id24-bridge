#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
app="build/iD24 Bridge.app"
mkdir -p "$app/Contents/"{MacOS,Resources} build/Bridge.iconset
flags=(-fobjc-arc -mmacosx-version-min=14.0 -Wall -Werror -O2 -framework Cocoa -framework CoreAudio -framework AVFoundation)
clang "${flags[@]}" Icon.m -o build/icon
./build/icon
iconutil -c icns build/Bridge.iconset -o "$app/Contents/Resources/Bridge.icns"
clang "${flags[@]}" Main.m Router.m Panel.m -o "$app/Contents/MacOS/iD24 Bridge"
plutil -lint Info.plist Audio.entitlements
cp Info.plist "$app/Contents/Info.plist"
codesign --force --sign - --options runtime --entitlements Audio.entitlements --timestamp=none "$app"
codesign --verify --strict --verbose "$app"
