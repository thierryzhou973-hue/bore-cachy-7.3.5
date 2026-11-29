#!/bin/sh
# Applique les .ops un par un sur la config de base, sauvegarde un snapshot après
# chaque étape, puis génère :
#   - configs/config.bore-n4020-7.3.5      (config finale)
#   - build/snapshots/00-base, 01-cachy, 02..07-n4020...
# Les patchs git de la série seront produits par diff de snapshots (voir git log).
set -eu
TREE="$1"; BASE="$2"; OUTDIR="$3"; shift 3
PROJ="$(cd "$(dirname "$0")/.." && pwd)"
rm -rf "$OUTDIR"; mkdir -p "$OUTDIR"
WORK="$OUTDIR/cur.config"
cp "$BASE" "$WORK"
i=0
cp "$WORK" "$OUTDIR/$(printf '%02d' $i)-base.config"
for ops in "$@"; do
    i=$((i+1))
    name="$(basename "$ops" .ops)"
    # shellcheck disable=SC2046
    "$TREE/scripts/config" --file "$WORK" $(grep -vE '^\s*(#|$)' "$ops" | tr '\n' ' ')
    cp "$WORK" "$OUTDIR/$(printf '%02d' $i)-${name}.config"
done
cp "$WORK" "$PROJ/configs/config.bore-n4020-7.3.5"
echo "snapshots dans $OUTDIR ; config finale : $PROJ/configs/config.bore-n4020-7.3.5"
