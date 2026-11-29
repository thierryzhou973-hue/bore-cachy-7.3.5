#!/bin/sh
# Applique les tweaks CachyOS d'origine puis la série N4020 sur la config de base,
# avec le scripts/config officiel de l'arbre noyau. Usage:
#   apply-config.sh <arbre-noyau> <config-base> <config-sortie> <ops...>
set -eu
TREE="$1"; BASE="$2"; OUT="$3"; shift 3
WORK="$(mktemp)"
cp "$BASE" "$WORK"
for ops in "$@"; do
    echo "== application de $ops"
    # shellcheck disable=SC2046
    "$TREE/scripts/config" --file "$WORK" $(grep -vE '^\s*(#|$)' "$ops" | tr '\n' ' ')
done
cp "$WORK" "$OUT"
rm -f "$WORK"
echo "== config écrite : $OUT"
