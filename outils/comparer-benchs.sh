#!/usr/bin/env bash
# comparer-benchs.sh — compare deux bancs produits par benchmarks/bench.sh
#
# Les CSV ont la forme : date,kernel,label,metric,value,unit
# (les lignes qui ne respectent pas cette forme sont ignorées : bench.sh ajoute
#  du texte brut en fin de fichier).
#
# Usage :
#   bash outils/comparer-benchs.sh bench-avant-*.csv bench-apres-*.csv
#   bash outils/comparer-benchs.sh --markdown avant.csv apres.csv > tableau.md
#   bash outils/comparer-benchs.sh --strict   avant.csv apres.csv   # sort 1 si régression
#
# Sens de lecture : par défaut « plus bas = mieux » (latence, durée, conso, boot).
# Les métriques listées dans MIEUX_EN_HAUT sont lues à l'envers (mémoire
# disponible, fréquence). Le seuil de stabilité évite de commenter le bruit.

set -uo pipefail

MIEUX_EN_HAUT="mem_available_kb cpu0_freq_mhz slab_reclaimable_kb nproc modules_count"
SEUIL_PCT="${SEUIL_PCT:-2}"      # en dessous, on déclare « stable »
MARKDOWN=0
STRICT=0

while [ $# -gt 0 ]; do
  case "$1" in
    --markdown) MARKDOWN=1; shift ;;
    --strict)   STRICT=1; shift ;;
    -h|--help)  sed -n '2,20p' "$0"; exit 0 ;;
    *) break ;;
  esac
done

AVANT="${1:-}"; APRES="${2:-}"
if [ -z "$AVANT" ] || [ -z "$APRES" ]; then
  echo "usage : $0 [--markdown] [--strict] <avant.csv> <apres.csv>" >&2
  exit 2
fi
for f in "$AVANT" "$APRES"; do
  [ -r "$f" ] || { echo "fichier illisible : $f" >&2; exit 2; }
done

lire() { # $1 = fichier ; sort « metric<TAB>value<TAB>unit » (valeurs numériques seulement)
  awk -F, '
    $1 == "date" && $4 == "metric" { next }           # en-tête
    NF == 6 && $4 ~ /^[a-z0-9_]+$/ && $5 ~ /^-?[0-9]+(\.[0-9]+)?$/ {
      print $4 "\t" $5 "\t" $6
    }
  ' "$1"
}

# Dernière valeur de chaque métrique (une métrique peut apparaître plusieurs fois).
normaliser() { awk -F'\t' '{ v[$1]=$2; u[$1]=$3 } END { for (m in v) print m "\t" v[m] "\t" u[m] }' | sort; }

A=$(lire "$AVANT"  | normaliser)
B=$(lire "$APRES"  | normaliser)

if [ -z "$A" ] || [ -z "$B" ]; then
  echo "aucune métrique exploitable dans les CSV fournis" >&2
  exit 2
fi

ligne() { # $1 = métrique ; affiche « metric|avant|apres|delta|pct|verdict »
  local m="$1" a b u sens
  a=$(printf '%s\n' "$A" | awk -F'\t' -v m="$m" '$1==m {print $2; exit}')
  b=$(printf '%s\n' "$B" | awk -F'\t' -v m="$m" '$1==m {print $2; exit}')
  u=$(printf '%s\n' "$A" | awk -F'\t' -v m="$m" '$1==m {print $3; exit}')
  [ -z "$u" ] && u=$(printf '%s\n' "$B" | awk -F'\t' -v m="$m" '$1==m {print $3; exit}')
  [ -z "$a" ] && a="NA"
  [ -z "$b" ] && b="NA"
  sens="bas"
  case " $MIEUX_EN_HAUT " in *" $m "*) sens="haut" ;; esac
  if [ "$a" = "NA" ] || [ "$b" = "NA" ]; then
    printf '%s|%s|%s|NA|NA|mesure absente|%s\n' "$m" "$a" "$b" "$u"
    return
  fi
  awk -v m="$m" -v a="$a" -v b="$b" -v u="$u" -v s="$sens" -v seuil="$SEUIL_PCT" 'BEGIN {
    d = b - a
    pct = (a == 0) ? 0 : (d / a) * 100
    # amélioration > 0 : positive si la valeur va dans le bon sens
    amel = (s == "bas") ? -pct : pct
    if (amel > seuil)       v = "gain"
    else if (amel < -seuil) v = "REGRESSION"
    else                    v = "stable"
    printf "%s|%.3f|%.3f|%+.3f|%+.1f%%|%s|%s\n", m, a, b, d, pct, v, u
  }'
}

metriques=$(printf '%s\n%s\n' "$A" "$B" | cut -f1 | grep -v '^$' | sort -u)
resultats=""
for m in $metriques; do
  resultats+="$(ligne "$m")"$'\n'
done

if [ "$MARKDOWN" = "1" ]; then
  printf '| Métrique | avant | après | écart | %% | verdict | unité |\n'
  printf '|---|---|---|---|---|---|---|\n'
  printf '%s' "$resultats" | while IFS='|' read -r m a b d p v u; do
    [ -z "$m" ] && continue
    printf '| `%s` | %s | %s | %s | %s | %s | %s |\n' "$m" "$a" "$b" "$d" "$p" "$v" "$u"
  done
else
  printf '%-28s %12s %12s %10s %9s  %s\n' METRIQUE AVANT APRES ECART PCT VERDICT
  printf '%s' "$resultats" | while IFS='|' read -r m a b d p v u; do
    [ -z "$m" ] && continue
    printf '%-28s %12s %12s %10s %9s  %s\n' "$m" "$a" "$b" "$d" "$p" "$v"
  done
fi

gains=$(printf '%s' "$resultats" | grep -c '|gain|')
regressions=$(printf '%s' "$resultats" | grep -c '|REGRESSION|')
manquantes=$(printf '%s' "$resultats" | grep -c '|mesure absente|')

{
  echo
  echo "bilan : $gains gain(s), $regressions régression(s), $manquantes mesure(s) absente(s)"
  echo "seuil de stabilité : ${SEUIL_PCT} % — « plus bas = mieux » sauf : $MIEUX_EN_HAUT"
  echo "avant : $AVANT"
  echo "après : $APRES"
} >&2

if [ "$STRICT" = "1" ] && [ "$regressions" -gt 0 ]; then
  exit 1
fi
exit 0
