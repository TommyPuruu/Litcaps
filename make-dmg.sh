#!/bin/zsh
# Compila l'app e crea Litcaps.dmg accanto alla cartella del progetto.
set -euo pipefail
cd "${0:A:h}"; ./build.sh; source Tools/env.sh
S=build.noindex/dmg; rm -rf $S; mkdir $S
ditto --noextattr --noqtn Litcaps.app $S/Litcaps.app; ln -s /Applications $S/Applicazioni
O="${0:A:h:h}/Litcaps.dmg"; rm -f "$O"
hdiutil create -volname Litcaps -srcfolder $S -ov -format UDZO "$O" 2>&1 | grep -vE 'deprecated|created|^\.*$' || true; rm -rf $S
hdiutil verify "$O" >/dev/null 2>&1 || { echo "DMG non creato" >&2; exit 1 }
echo "DMG: $O"
