set -eu
cd "$(dirname "$0")"
mkdir -p .build
sh rust.sh
app="StudyNotch.app/Contents"
sh modules.sh
sh display.sh
mkdir -p "$app/MacOS" "$app/Resources"
swift Tools/Icon.swift
iconutil -c icns .build/StudyNotch.iconset -o "$app/Resources/StudyNotch.icns"
cp LICENSE "$app/Resources/"
cp *-LICENSE.txt "$app/Resources/"
cp Modules/OpenDisplay/LICENSE "$app/Resources/OpenDisplay-LICENSE.txt"
bash Modules/Music/build.sh "$PWD/$app"
cp Orbs.html "$app/Resources/"
swiftc -swift-version 6 -I Rust -I .build/lib -L .build/lib -lOatsCapture -lOatsCore -lStudyCore -lsqlite3 Modules/oats/*.swift -o "$app/MacOS/oats"
strip -S "$app/MacOS/oats"
codesign --force -s - "$app/MacOS/oats"
swiftc -I Rust -I .build/lib -L .build/lib -lDisplayMini -lCoreGraphicsProvider -lExperimentalLifecycleProvider -lOpenDisplayDesignSystem -lTopologyCore -lAutomationSchema -lSceneEngine -lProviderInterfaces -lDisplayDomain -lShotMini -lOatsMini -lOatsCapture -lOatsCore -lStudyCore -lsqlite3 -swift-version 5 main.swift SharedPalette.swift Orbs.swift Modules/Music/*.swift Modules/Maccy/*.swift Modules/Lockin/*.swift -o "$app/MacOS/Countdown"
strip -S "$app/MacOS/Countdown"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Countdown</string>
<key>CFBundleIdentifier</key><string>io.github.yifanliu-ai.StudyNotch</string>
<key>CFBundleIconFile</key><string>StudyNotch.icns</string>
<key>CFBundleName</key><string>StudyNotch</string>
<key>CFBundleDisplayName</key><string>StudyNotch</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>3.0</string>
<key>NSLocationUsageDescription</key><string>仅在选择使用当前位置时，用于计算日出和日落。</string>
<key>NSMicrophoneUsageDescription</key><string>OpenOats 录制会议中的麦克风声音。</string>
<key>NSAudioCaptureUsageDescription</key><string>OpenOats 录制会议中的系统声音。</string>
<key>NSCalendarsFullAccessUsageDescription</key><string>允许使用日历事件命名会议。</string>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLSchemes</key><array><string>doubleshot</string><string>openoats</string></array></dict></array>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force -s - "StudyNotch.app"
"$app/MacOS/Countdown" --test
