#!/bin/sh
set -eu
cd "$(dirname "$0")"
app="StudyNotch.app/Contents"
mkdir -p "$app/MacOS"
swiftc -swift-version 5 Schedule.swift Checks.swift main.swift -o "$app/MacOS/StudyNotch"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>StudyNotch</string>
<key>CFBundleIdentifier</key><string>io.github.yifanliu-ai.studynotch</string>
<key>CFBundleName</key><string>StudyNotch</string>
<key>CFBundleDisplayName</key><string>StudyNotch</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force -s - "StudyNotch.app"
"$app/MacOS/StudyNotch" --test
