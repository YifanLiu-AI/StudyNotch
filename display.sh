set -eu
cd "$(dirname "$0")"
out=.build/lib
mkdir -p "$out"
inputs=display.sh
for module in DisplayDomain ProviderInterfaces SceneEngine AutomationSchema TopologyCore OpenDisplayDesignSystem CoreGraphicsProvider ExperimentalLifecycleProvider DisplayMini;do
  dir="$module"
  shared=""
  if [ "$module" = DisplayMini ]; then dir=App; shared=SharedPalette.swift; fi
  lib="$out/lib$module.a"
  for file in $inputs $shared Modules/OpenDisplay/$dir/*.swift;do
    if [ "$file" -nt "$lib" ] || [ ! -f "$out/$module.swiftmodule" ];then
      swiftc -swift-version 6 -parse-as-library -whole-module-optimization -I "$out" -emit-library -static -emit-module -module-name "$module" -emit-module-path "$out/$module.swiftmodule" $shared Modules/OpenDisplay/$dir/*.swift -o "$lib"
      break
    fi
  done
  inputs="$inputs $lib"
done
