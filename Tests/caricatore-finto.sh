#!/bin/bash
# Finge il caricatore: stesse righe, nessuna tastiera
[ "$1" = flash ] && [ -s "$2" ] || exit 2
echo "Tieni premuti..." >&2
case "$MODO" in
 bene) sleep 0.3; echo "Entering CDBoot (via_bootloader_jump)..." >&2; for n in 1 200 400; do sleep 0.2; echo "[$n/400] x" >&2; done;;
 rifiutato) sleep 0.3; echo "Error: Aggiornamento non autorizzato" >&2; exit 1;;
 interrotto) echo "Entering CDBoot (x)..." >&2; echo "[1/400] x" >&2; sleep 0.2; echo "Error: HID" >&2; exit 1;;
 annulla) exec sleep 30;;
esac
