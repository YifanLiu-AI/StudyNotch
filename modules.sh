set -eu
cd "$(dirname "$0")"
mkdir -p .build/lib
compile() {
  name=$1
  shift
  lib=.build/lib/lib$name.a
  for input in "$@" modules.sh Rust/bridge.h; do
    if [ "$input" -nt "$lib" ] || [ ! -f ".build/lib/$name.swiftmodule" ]; then
      swiftc -swift-version 6 -parse-as-library -whole-module-optimization -I Rust -I .build/lib -emit-library -static -emit-module -module-name "$name" -emit-module-path ".build/lib/$name.swiftmodule" "$@" -o "$lib" || exit 1
      break
    fi
  done
}
compile OatsCore Modules/OatsCore/*.swift
compile OatsCapture Modules/OatsCapture/*.swift
compile OatsMini SharedPalette.swift Modules/OpenOats/*.swift
compile ShotMini SharedPalette.swift Modules/DoubleShot/Core/*.swift Modules/DoubleShot/UI/*.swift Modules/DoubleShot/Agents/*.swift Modules/DoubleShot/Embedded.swift
