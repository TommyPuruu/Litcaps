#!/bin/zsh
# Compila Litcaps.app in questa cartella. Serve Xcode 26 o successivo (per l'icona).
set -euo pipefail
cd "${0:A:h}"; source Tools/env.sh
B=build.noindex; rm -rf $B/app; mkdir -p $B/app/Contents/{MacOS,Resources,Helpers}; A=$B/app/Contents
# Firmware incluso: l'ultima versione in Firmware/bin
F=(Firmware/bin/sk61-mac-*.bin(On)); V=${${F[1]:t:r}#sk61-mac-}; H=$(shasum -a 256 $F[1] | cut -c1-64)
cp $F[1] $A/Resources/firmware.bin
T="arm64-apple-macos26.0"; P=(-file-prefix-map "$PWD=.")
( xcrun actool App/Litcaps.icon --compile $A/Resources --platform macosx --minimum-deployment-target 26.0 --app-icon Litcaps \
    --output-partial-info-plist $B/icona.plist --errors --warnings --output-format human-readable-text ) > $B/icona.log 2>&1 & icona=$!
xcrun clang++ -std=c++20 -Os -target $T -ffile-prefix-map="$PWD=." Caricatore/{main,cdboot,via,hid_macos}.cpp -framework IOKit -framework CoreFoundation -o $A/Helpers/caricatore & car=$!
xcrun clang -O2 -Wall -Wextra -target $T -ffile-prefix-map="$PWD=." -c Firmware/src/effects.c -o $B/effects.o
xcrun swiftc -swift-version 5 -Osize -wmo -target $T $P -module-cache-path $B/cache -import-objc-header App/ponte.h App/*.swift $B/effects.o -o $A/MacOS/Litcaps
wait $car; wait $icona || { cat $B/icona.log; exit 1 }
[[ -e $A/Resources/Assets.car ]] || { cat $B/icona.log; exit 1 }
xcrun strip -Sx $A/MacOS/Litcaps $A/Helpers/caricatore
sed -e "s/@FIRMWARE@/$V/" -e "s/@SHA@/$H/" App/Info.plist > $A/Info.plist; plutil -lint -s $A/Info.plist
codesign --force -s - $A/Helpers/caricatore 2>/dev/null; codesign --force -s - $B/app 2>/dev/null
rm -rf Litcaps.app; mv $B/app Litcaps.app; codesign --verify --deep --strict Litcaps.app
echo "Litcaps.app con firmware $V"
