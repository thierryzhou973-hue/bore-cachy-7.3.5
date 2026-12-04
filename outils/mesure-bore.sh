#!/usr/bin/env bash
# mesure-bore.sh — mesure le gain réel de BORE sur le MÊME noyau.
#
# BORE se règle à chaud : /proc/sys/kernel/sched_bore (0 = EEVDF seul, 1 = BORE).
# Ce script alterne les deux états sous une charge identique, plusieurs fois,
# et compare les médianes. Il restaure toujours la valeur d'origine.
#
# Métriques :
#   latence_max_us   — cyclictest, priorité FIFO (si rt-tests + root)
#   reveil_ms        — sonde portable : temps réel de 200 sommeils de 1 ms
#                      (une tâche qui dort beaucoup doit rester réactive)
#   debit_ms         — hackbench (ou, à défaut, un calcul awk fixe)
#
# Usage :
#   sudo bash outils/mesure-bore.sh
#   REPETITIONS=5 DUREE=20 bash outils/mesure-bore.sh
#   BORE_SYSCTL=/tmp/faux-sysctl NPROC_CHARGE=0 bash outils/mesure-bore.sh   # simulation
#
# Décision : BORE est recommandé si la latence gagne >= SEUIL_PCT % et si le
# débit ne régresse pas de plus de TOLERANCE_PCT %. Aucun gain n'est annoncé
# par ce script : il produit des chiffres, ou il dit qu'il n'a pas pu mesurer.

set -uo pipefail

SYSCTL="${BORE_SYSCTL:-/proc/sys/kernel/sched_bore}"
REPETITIONS="${REPETITIONS:-3}"
DUREE="${DUREE:-10}"
SEUIL_PCT="${SEUIL_PCT:-5}"
TOLERANCE_PCT="${TOLERANCE_PCT:-10}"
NPROC_CHARGE="${NPROC_CHARGE:-$(nproc 2>/dev/null || echo 2)}"
CYCLICTEST="${CYCLICTEST:-cyclictest}"
HACKBENCH="${HACKBENCH:-hackbench}"
NTFY_TOPIC="${NTFY_TOPIC:-}"
SORTIE="${SORTIE:-$HOME/mesures-noyau/bore-$(date +%Y%m%d-%H%M%S).txt}"
mkdir -p "$(dirname "$SORTIE")"

log() { printf '%s\n' "$*" | tee -a "$SORTIE"; }

charge_pids=()
nettoyer() {
  for p in "${charge_pids[@]:-}"; do
    [ -n "${p:-}" ] && kill "$p" 2>/dev/null
  done
  charge_pids=()
}
trap 'nettoyer' EXIT INT TERM

demarrer_charge() {
  nettoyer
  [ "$NPROC_CHARGE" -le 0 ] && return 0
  local i=0
  while [ "$i" -lt "$NPROC_CHARGE" ]; do
    ( while :; do :; done ) &
    charge_pids+=("$!")
    i=$((i + 1))
  done
}

valeur_bore() { cat "$SYSCTL" 2>/dev/null | tr -d '[:space:]'; }
ecrire_bore() { printf '%s' "$1" > "$SYSCTL" 2>/dev/null; }

# --- sondes -----------------------------------------------------------------

latence_cyclictest() { # µs max, ou vide
  command -v "$CYCLICTEST" >/dev/null 2>&1 || return 0
  [ "$(id -u)" = "0" ] || return 0
  local boucles=$(( DUREE * 1000 ))
  "$CYCLICTEST" -m -S -p 90 -i 1000 -l "$boucles" 2>/dev/null \
    | grep -oiE '(max|lat_max)[[:space:]]*:?[[:space:]]*[0-9]+' | grep -oE '[0-9]+$' | tail -1
}

sonde_reveil() { # ms réels pour 200 sommeils de 1 ms
  local t0 t1
  t0=$(date +%s%N)
  local i=0
  while [ "$i" -lt 200 ]; do sleep 0.001; i=$((i + 1)); done
  t1=$(date +%s%N)
  echo $(( (t1 - t0) / 1000000 ))
}

debit() { # ms : hackbench si présent, sinon calcul awk fixe
  local t0 t1
  if command -v "$HACKBENCH" >/dev/null 2>&1; then
    t0=$(date +%s%N)
    "$HACKBENCH" -l 20000 >/dev/null 2>&1
    t1=$(date +%s%N)
  else
    t0=$(date +%s%N)
    awk 'BEGIN { x = 0; for (i = 0; i < 3000000; i++) x += i }'
    t1=$(date +%s%N)
  fi
  echo $(( (t1 - t0) / 1000000 ))
}

mediane() { # médiane d'une liste de nombres sur stdin
  sort -n | awk '{ v[NR] = $1 } END { if (NR == 0) { print "NA"; exit }
    if (NR % 2) print v[(NR + 1) / 2]; else printf "%.1f", (v[NR / 2] + v[NR / 2 + 1]) / 2 }'
}

# --- garde-fous -------------------------------------------------------------

if [ ! -r "$SYSCTL" ]; then
  log "=== mesure-bore $(date '+%d/%m/%Y %H:%M') ==="
  log "ERREUR : $SYSCTL illisible — BORE n'est pas compilé dans ce noyau"
  log "(CONFIG_SCHED_BORE=n) ou le noyau n'est pas celui attendu. Rien à mesurer."
  exit 3
fi

ORIGINE=$(valeur_bore)
log "=== mesure-bore $(date '+%d/%m/%Y %H:%M') ==="
log "noyau : $(uname -r) — cmdline : $(cat /proc/cmdline 2>/dev/null)"
log "sysctl : $SYSCTL — valeur d'origine : $ORIGINE"
log "répétitions : $REPETITIONS (alternées 0/1) — charge : $NPROC_CHARGE processus"
log "durée cyclictest : ${DUREE}s — seuil latence : ${SEUIL_PCT}% — tolérance débit : ${TOLERANCE_PCT}%"
log "outils : cyclictest=$(command -v "$CYCLICTEST" >/dev/null 2>&1 && echo oui || echo non), hackbench=$(command -v "$HACKBENCH" >/dev/null 2>&1 && echo oui || echo non)"
log ""

if ! ecrire_bore "$ORIGINE"; then
  log "ERREUR : écriture impossible dans $SYSCTL (sudo requis). Aucune modification."
  exit 4
fi

declare -A LAT DEBIT REVEIL
for mode in 0 1; do
  LAT[$mode]=""; DEBIT[$mode]=""; REVEIL[$mode]=""
done

for rep in $(seq 1 "$REPETITIONS"); do
  for mode in 0 1; do
    ecrire_bore "$mode" || { log "ERREUR : écriture de $mode refusée"; exit 4; }
    demarrer_charge
    sleep 1   # laisse la charge s'installer avant de mesurer

    l=$(latence_cyclictest); [ -n "${l:-}" ] && LAT[$mode]+="$l"$'\n'
    r=$(sonde_reveil);          REVEIL[$mode]+="$r"$'\n'
    d=$(debit);                 DEBIT[$mode]+="$d"$'\n'

    nettoyer
    log "répétition $rep — sched_bore=$mode : latence=${l:-NA} us, réveil=${r} ms, débit=${d} ms"
    sleep 2   # respiration thermique entre deux mesures
  done
done

# --- résultats --------------------------------------------------------------

resultat() { # $1 = nom, $2 = tableau 0, $3 = tableau 1, $4 = sens (bas|haut)
  local m0 m1
  m0=$(printf '%s' "$2" | mediane)
  m1=$(printf '%s' "$3" | mediane)
  awk -v n="$1" -v a="$m0" -v b="$m1" -v s="$4" 'BEGIN {
    if (a == "NA" || b == "NA") { printf "%s|%s|%s|NA|NA|non mesurable\n", n, a, b; exit }
    d = b - a; pct = (a == 0) ? 0 : d / a * 100
    amel = (s == "bas") ? -pct : pct
    printf "%s|%.1f|%.1f|%+.1f|%+.1f%%|%s\n", n, a, b, d, pct,
      (amel > 0) ? "mieux avec BORE" : (amel < 0 ? "moins bien avec BORE" : "identique")
  }'
}

log ""
log "--- RÉSULTATS (médianes) ---"
RES_LAT=$(resultat latence_max_us "${LAT[0]}" "${LAT[1]}" bas)
RES_REV=$(resultat reveil_ms     "${REVEIL[0]}" "${REVEIL[1]}" bas)
RES_DEB=$(resultat debit_ms      "${DEBIT[0]}" "${DEBIT[1]}" bas)

for r in "$RES_LAT" "$RES_REV" "$RES_DEB"; do
  IFS='|' read -r n a b d p v <<<"$r"
  log "$(printf '%-16s sans BORE=%-8s avec BORE=%-8s écart=%-8s %-8s %s' "$n" "$a" "$b" "$d" "$p" "$v")"
done

# --- décision ---------------------------------------------------------------

LAT_PCT=$(printf '%s' "$RES_LAT" | cut -d'|' -f5 | tr -d '%')
REV_PCT=$(printf '%s' "$RES_REV" | cut -d'|' -f5 | tr -d '%')
DEB_PCT=$(printf '%s' "$RES_DEB" | cut -d'|' -f5 | tr -d '%')

# On juge la latence sur la meilleure sonde disponible : cyclictest d'abord,
# sinon la sonde de réveil. Une sonde non mesurable ne compte pas.
JUGEMENT=""; JUGEMENT_PCT=""
if [ -n "$LAT_PCT" ] && [ "$LAT_PCT" != "NA" ]; then
  JUGEMENT="latence_max_us"; JUGEMENT_PCT="$LAT_PCT"
elif [ -n "$REV_PCT" ] && [ "$REV_PCT" != "NA" ]; then
  JUGEMENT="reveil_ms"; JUGEMENT_PCT="$REV_PCT"
fi

log ""
log "--- DÉCISION ---"
VERDICT="INDÉTERMINÉ"
if [ -z "$JUGEMENT" ]; then
  log "aucune sonde de latence exploitable : rien à conclure"
else
  ok_lat=$(awk -v p="$JUGEMENT_PCT" -v s="$SEUIL_PCT" 'BEGIN { print (-p >= s) ? 1 : 0 }')
  ok_deb=$(awk -v p="${DEB_PCT:-0}" -v t="$TOLERANCE_PCT" 'BEGIN {
    if (p == "NA" || p == "") { print 1; exit } print (p <= t) ? 1 : 0 }')
  log "sonde retenue : $JUGEMENT ($JUGEMENT_PCT % — seuil $SEUIL_PCT %)"
  log "débit : ${DEB_PCT:-NA} % (tolérance $TOLERANCE_PCT %)"
  if [ "$ok_lat" = "1" ] && [ "$ok_deb" = "1" ]; then
    VERDICT="BORE RECOMMANDÉ"
    log "VERDICT : $VERDICT — la latence gagne assez, le débit ne régresse pas"
  elif [ "$ok_lat" = "0" ]; then
    VERDICT="PAS DE GAIN MESURABLE"
    log "VERDICT : $VERDICT — la latence ne gagne pas $SEUIL_PCT %"
  else
    VERDICT="BORE DÉFAVORABLE"
    log "VERDICT : $VERDICT — le débit régresse de plus de $TOLERANCE_PCT %"
  fi
fi

ecrire_bore "$ORIGINE"
log ""
log "sched_bore restauré à $ORIGINE (valeur d'origine)"
log "pour appliquer la recommandation : sudo sysctl -w kernel.sched_bore=1"
log "rapport : $SORTIE"

if [ -n "$NTFY_TOPIC" ]; then
  curl -s -m 10 -H "Title: mesure BORE" \
    -d "$VERDICT — rapport $(basename "$SORTIE")" \
    "https://ntfy.sh/$NTFY_TOPIC" >/dev/null 2>&1 \
    && log "ntfy : envoyé" || log "ntfy : échec (rapport conservé localement)"
fi

exit 0
