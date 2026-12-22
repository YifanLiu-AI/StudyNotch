set -eu
cd "$(dirname "$0")"
root="$1"
fw="$root/Frameworks/MediaRemoteAdapter.framework"
mkdir -p "$fw/Versions/A/Resources"
cat >"$fw/Versions/A/Resources/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MediaRemoteAdapter</string>
<key>CFBundleIdentifier</key><string>com.vandenbe.MediaRemoteAdapter</string>
<key>CFBundlePackageType</key><string>FMWK</string>
<key>CFBundleVersion</key><string>1</string>
</dict></plist>
PLIST
ln -sfn A "$fw/Versions/Current"
ln -sfn Versions/Current/Resources "$fw/Resources"
ln -sfn Versions/Current/MediaRemoteAdapter "$fw/MediaRemoteAdapter"
clang -Os -dynamiclib -fobjc-arc -Iinclude -Isrc src/{adapter,private,utility}/*.m -framework Foundation -framework AppKit -framework UniformTypeIdentifiers -install_name @rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter -o "$fw/Versions/A/MediaRemoteAdapter"
codesign -fs - "$fw"
mkdir -p "$root/Resources"
cp bin/mediaremote-adapter.pl "$root/Resources/"
cp LICENSE "$root/Resources/MediaRemote-LICENSE.txt"
