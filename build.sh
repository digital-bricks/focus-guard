#!/bin/zsh
# Builds Focus Guard.app next to this script. Run it with: open "focus-guard/Focus Guard.app"
set -e
cd ${0:A:h}
APP="Focus Guard.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
swiftc -O -o "$APP/Contents/MacOS/FocusGuard" FocusGuard.swift
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.github.digital-bricks.focus-guard</string>
  <key>CFBundleName</key><string>Focus Guard</string>
  <key>CFBundleExecutable</key><string>FocusGuard</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
EOF
codesign --force --sign - "$APP"
echo "built $PWD/$APP"
clang -dynamiclib -O2 -fobjc-arc -arch arm64 -arch x86_64 -framework AppKit -o quiet-launch/libQuietLaunch.dylib quiet-launch/QuietLaunch.m
codesign --force --sign - quiet-launch/libQuietLaunch.dylib
echo "built $PWD/quiet-launch/libQuietLaunch.dylib"
