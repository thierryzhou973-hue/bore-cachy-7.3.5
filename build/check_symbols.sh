#!/bin/sh
# Vérifie que chaque symbole des fichiers .ops existe bien dans l'arbre Kconfig 7.3.5
# (grep "config SYM" / "menuconfig SYM" sur tous les Kconfig).
# Usage: check_symbols.sh <arbre-noyau> <ops...>
set -u
TREE="$1"; shift
missing=0
for ops in "$@"; do
    while IFS= read -r line; do
        case "$line" in ''|\#*) continue;; esac
        op="${line%% *}"; arg="${line#* }"
        case "$op" in
            -e|-d|-m|-u) sym="${arg%% *}";;
            --set-val|--set-str|-E|-D|-M) sym="${arg%% *}";;
            *) continue;;
        esac
        if ! grep -rqE "^[[:space:]]*(menu)?config ${sym}([[:space:]]|$)" "$TREE" --include='Kconfig*'; then
            echo "ABSENT de l'arbre 7.3.5 : $sym   (depuis $ops)"
            missing=$((missing+1))
        fi
    done < "$ops"
done
if [ "$missing" -eq 0 ]; then echo "OK : tous les symboles des .ops existent dans $TREE"; else echo "$missing symbole(s) absent(s)"; exit 1; fi
