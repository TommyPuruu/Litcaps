#!/bin/zsh
# Ricompila il firmware con nds32le-elf-gcc (TOOLCHAIN_BIN in local.env). Risultato: Firmware/build/sk61_via.bin
set -euo pipefail
cd "${0:A:h}/.."; source Tools/env.sh
# make non accetta spazi nel percorso: si compila in una copia
D=$(mktemp -d /tmp/sk61fw.XXXX); trap 'rm -rf "$D"' EXIT
cp -R Firmware/{Makefile,src,wt59f164.ld} $D/
make -C $D -j6 TOOLCHAIN_BIN="${TOOLCHAIN_BIN:-}"
mkdir -p Firmware/build; cp $D/build/sk61_via.{bin,elf} Firmware/build/
shasum -a 256 Firmware/build/sk61_via.bin Firmware/bin/*.bin
