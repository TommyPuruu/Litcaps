#!/bin/zsh
# Prove senza tastiera: la logica del firmware e l'app girano contro una SK61 simulata.
set -uo pipefail
cd "${0:A:h}"; source Tools/env.sh; B=build.noindex
./Tests/prova.sh > $B/firmware.log 2>&1; f=$?
grep -E 'ERRORE|error:|runtime|TOTALE|MEMORIA' $B/firmware.log
[[ -d Litcaps.app ]] || ./build.sh || exit 1
S="$PWD/Tests/sim/simulatore"; L=Litcaps.app/Contents/MacOS/Litcaps
$L --simula "$S" --caricatore "$PWD/Tests/caricatore-finto.sh" --prova > $B/app.log 2>&1 & a=$!
$L --simula "$S" --prova-finestra > $B/finestra.log 2>&1 & w=$!
wait $a; r=$?; wait $w; grep -E 'ERRORE|APP' $B/app.log; cat $B/finestra.log
echo "app: $(grep -c '  ok' $B/app.log) controlli riusciti"
exit $(( f || r ))
