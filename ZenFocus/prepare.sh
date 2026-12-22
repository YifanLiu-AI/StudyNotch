#!/bin/sh
set -eu
cd "$(dirname "$0")"
dest="$(getconf DARWIN_USER_DIR >/dev/null; /usr/bin/dscl . -read "/Users/$(id -un)" NFSHomeDirectory | cut -d' ' -f2-)/Library/Application Support"
host="$dest/StudyCountdown/ZenFocus"
man="$dest/Mozilla/NativeMessagingHosts/local.studycountdown.focus.json"
test ! -e "$man" && test ! -e "$host/relay" || { echo 'Already registered. Check existing host first.';exit 1; }
mkdir -p "$host" "$(dirname "$man")"
swiftc Relay.swift -o "$host/relay"
codesign -s - "$host/relay"
printf '{"name":"local.studycountdown.focus","description":"Study Countdown Zen session","type":"stdio","path":"%s/relay","allowed_extensions":["zen-focus@studycountdown.local"]}\n' "$host" > "$man"
