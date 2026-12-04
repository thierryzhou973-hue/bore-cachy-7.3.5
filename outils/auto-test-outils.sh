#!/usr/bin/env bash
# auto-test-outils.sh — vérifie les outils de mesure sans toucher au système.
#
# Tout se passe sur des données simulées : faux sysctl, faux cyclictest, faux
# hackbench, faux CSV. Aucun réglage réel n'est modifié, aucun sudo requis.
#
# Usage : bash outils/auto-test-outils.sh
# Sortie : une ligne par cas (OK / ECHEC), code 1 si un cas échoue.

set -uo pipefail

RACINE="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
echecs=0
ok()   { printf 'OK    %s\n' "$1"; }
ko()   { printf 'ECHEC %s — %s\n' "$1" "$2"; echecs=$((echecs + 1)); }

mkdir -p "$TMP/bin"

# --- faux outils ------------------------------------------------------------
# cyclictest : 180 µs sans BORE, 120 µs avec (BORE améliore la latence)
cat > "$TMP/bin/cyclictest" <<'EOF'
#!/usr/bin/env bash
v=$(cat "${BORE_SYSCTL:-/proc/sys/kernel/sched_bore}")
if [ "$v" = "1" ]; then echo "T: 0 Min: 4 Avg: 8 Max: 120"; else echo "T: 0 Min: 5 Avg: 11 Max: 180"; fi
EOF
# hackbench : stable par défaut ; la variante « lent » simule une régression.
# Les durées sont volontairement longues (0,5 s / 1,0 s) : sur une machine
# partagée, 0,2 s de mesure donne un bruit relatif de plus de 10 %.
cat > "$TMP/bin/hackbench" <<'EOF'
#!/usr/bin/env bash
v=$(cat "${BORE_SYSCTL:-/proc/sys/kernel/sched_bore}")
if [ "$v" = "1" ] && [ -n "${HACKBENCH_LENT:-}" ]; then sleep 1.0; else sleep 0.5; fi
EOF
chmod +x "$TMP/bin/cyclictest" "$TMP/bin/hackbench"

lancer_mesure() { # $1 = nom du cas ; $2 = fichier sysctl ; reste = variables d'env
  local nom="$1" sysctl="$2"; shift 2
  env PATH="$TMP/bin:$PATH" BORE_SYSCTL="$sysctl" NPROC_CHARGE=0 \
      REPETITIONS=2 DUREE=1 TOLERANCE_PCT=25 SORTIE="$TMP/$nom.txt" "$@" \
      bash "$RACINE/outils/mesure-bore.sh" >"$TMP/$nom.out" 2>&1
  return $?
}

# --- cas 1 : latence meilleure, débit stable --------------------------------
echo 1 > "$TMP/sysctl1"
lancer_mesure cas1 "$TMP/sysctl1"
if grep -q 'BORE RECOMMANDÉ' "$TMP/cas1.out"; then ok "mesure-bore : latence meilleure + débit stable"
else ko "mesure-bore : latence meilleure + débit stable" "verdict attendu BORE RECOMMANDÉ, obtenu : $(grep 'VERDICT' "$TMP/cas1.out" || echo 'aucun')"; fi

if [ "$(cat "$TMP/sysctl1")" = "1" ]; then ok "mesure-bore : valeur d'origine restaurée"
else ko "mesure-bore : valeur d'origine restaurée" "sysctl = $(cat "$TMP/sysctl1")"; fi

# --- cas 2 : débit en régression -------------------------------------------
echo 1 > "$TMP/sysctl2"
lancer_mesure cas2 "$TMP/sysctl2" HACKBENCH_LENT=1
if grep -q 'BORE DÉFAVORABLE' "$TMP/cas2.out"; then ok "mesure-bore : régression de débit détectée"
else ko "mesure-bore : régression de débit détectée" "verdict attendu BORE DÉFAVORABLE, obtenu : $(grep 'VERDICT' "$TMP/cas2.out" || echo 'aucun')"; fi

# --- cas 3 : BORE absent du noyau ------------------------------------------
lancer_mesure cas3 "$TMP/inexistant"
code=$?
if [ "$code" = "3" ] && grep -q 'BORE n' "$TMP/cas3.out"; then ok "mesure-bore : noyau sans BORE détecté (sortie 3)"
else ko "mesure-bore : noyau sans BORE détecté" "code $code, sortie : $(head -2 "$TMP/cas3.out" | tr '\n' ' ')"; fi

# --- cas 4 : comparer-benchs ------------------------------------------------
cat > "$TMP/avant.csv" <<'EOF'
date,kernel,label,metric,value,unit
2026-12-05T10:00:00+01:00,7.3.5-2-cachyos-bore,avant,cyclictest_max_lat,180,us
2026-12-05T10:00:00+01:00,7.3.5-2-cachyos-bore,avant,hackbench_time_ms,4200,ms
2026-12-05T10:00:00+01:00,7.3.5-2-cachyos-bore,avant,mem_available_kb,2100000,kb
2026-12-05T10:00:00+01:00,7.3.5-2-cachyos-bore,avant,kernel_version,7.3.5-2-cachyos-bore,string
startup: kernel=2.1s userspace=10.3s
EOF
cat > "$TMP/apres.csv" <<'EOF'
date,kernel,label,metric,value,unit
2026-12-05T11:00:00+01:00,7.3.5-cachyos-bore-n4020,apres,cyclictest_max_lat,120,us
2026-12-05T11:00:00+01:00,7.3.5-cachyos-bore-n4020,apres,hackbench_time_ms,4400,ms
2026-12-05T11:00:00+01:00,7.3.5-cachyos-bore-n4020,apres,mem_available_kb,2180000,kb
2026-12-05T11:00:00+01:00,7.3.5-cachyos-bore-n4020,apres,kernel_version,7.3.5-cachyos-bore-n4020,string
EOF
bash "$RACINE/outils/comparer-benchs.sh" "$TMP/avant.csv" "$TMP/apres.csv" >"$TMP/cmp.out" 2>&1
if grep -q 'cyclictest_max_lat.*gain' "$TMP/cmp.out" \
   && grep -q 'hackbench_time_ms.*REGRESSION' "$TMP/cmp.out" \
   && grep -q 'mem_available_kb.*gain' "$TMP/cmp.out"; then
  ok "comparer-benchs : gain, régression et sens inversé correctement détectés"
else
  ko "comparer-benchs : verdicts" "$(cat "$TMP/cmp.out" | tr '\n' ' ')"
fi

if ! grep -q 'kernel_version' "$TMP/cmp.out"; then ok "comparer-benchs : métriques non numériques ignorées"
else ko "comparer-benchs : métriques non numériques ignorées" "kernel_version apparaît dans le tableau"; fi

bash "$RACINE/outils/comparer-benchs.sh" --strict "$TMP/avant.csv" "$TMP/apres.csv" >/dev/null 2>&1
code=$?
if [ "$code" = "1" ]; then ok "comparer-benchs : --strict sort 1 quand il y a une régression"
else ko "comparer-benchs : --strict" "code attendu 1, obtenu $code"; fi

# --- cas 5 : bench.sh produit un CSV exploitable ----------------------------
cp "$RACINE/benchmarks/bench.sh" "$TMP/bench.sh"
( cd "$TMP" && PATH="$TMP/bin:$PATH" REPETITIONS=1 CYCLIC_LOOPS=1000 bash ./bench.sh test >/dev/null 2>&1 )
csv=$(ls "$TMP"/bench-test-*.csv 2>/dev/null | head -1)
if [ -n "$csv" ] && grep -q '^date,kernel,label,metric,value,unit$' "$csv" \
   && grep -q ',cyclictest_max_lat,' "$csv" && ! grep -qE ',,[a-z]+$' "$csv"; then
  ok "bench.sh : CSV valide, latence présente, aucune valeur vide"
else
  ko "bench.sh : CSV valide" "fichier=${csv:-absent} ; contenu : $(head -3 "${csv:-/dev/null}" | tr '\n' ' ')"
fi

echo
if [ "$echecs" -eq 0 ]; then
  echo "Tous les cas passent."
  exit 0
fi
echo "$echecs cas en échec."
exit 1
