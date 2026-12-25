#!/bin/zsh
# Esporta l'icona chiara e scura in Docs/ per il README.
cd "${0:A:h}/.." && source Tools/env.sh
I="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
for r in Default Dark; do
  "$I" App/Litcaps.icon --export-image --platform macOS --rendition $r --width 512 --height 512 --scale 1 --output-file "Docs/icon-${r:l}.png" >/dev/null
done
