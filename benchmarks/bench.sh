#!/usr/bin/env bash
# bench.sh — bancs avant/après pour le noyau BORE N4020 (Lenovo V15 IGL, Celeron N4020 2C/2T)
#
# Usage : sudo ./bench.sh <label>     ex: sudo ./bench.sh avant   (noyau linux-cachyos stock)
#                                        sudo ./bench.sh apres   (noyau linux-cachyos-bore-n4020)
# Produit : bench-<label>-<date>.csv (métriques) + affichage console.
# Paquets utiles sur CachyOS : rt-tests (cyclictest, hackbench), systemd, procps-ng, bc.
#
# v2 (05/12/2026) :
#   - latence et débit mesurés REPETITIONS fois, médiane retenue (le max d'un seul
#     passage est dominé par un pic isolé, pas par le noyau) ;
#   - parsing cyclictest insensible à la casse : la sortie réelle écrit « Max: »,
#     l'ancienne version cherchait « max » et renvoyait NA en silence ;
#   - suppression d'un bloc mort qui écrivait dans $OUT.tmp, fichier effacé ensuite ;
#   - état BORE, température et consommation ajoutés au CSV.
#
# Comparaison : bash outils/comparer-benchs.sh bench-avant-*.csv bench-apres-*.csv

set -u
LABEL="${1:-run}"
REPETITIONS="${REPETITIONS:-3}"
CYCLIC_LOOPS="${CYCLIC_LOOPS:-200000}"
OUT="bench-${LABEL}-$(date +%Y%m%d-%H%M%S).csv"
KERNEL="$(uname -r)"
CMDLINE="$(cat /proc/cmdline)"
GOV="$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || echo n/a)"
IOSCHED="$(cat "/sys/block/$(ls /sys/block 2>/dev/null | grep -E '^(nvme|mmc|sd)' | head -1)/queue/scheduler" 2>/dev/null | tr -d '[]' || true)"
[ -n "${IOSCHED:-}" ] || IOSCHED="n/a"

mediane() { sort -n | awk '{ v[NR] = $1 } END { if (NR == 0) { print "NA"; exit }
  if (NR % 2) print v[(NR + 1) / 2]; else printf "%.1f", (v[NR / 2] + v[NR / 2 + 1]) / 2 }'; }

{
  echo "date,kernel,label,metric,value,unit"
  emit() {
    local v="$2"
    [ -n "${v:-}" ] || v="NA"   # une case vide casserait la lecture du CSV
    echo "$(date -Iseconds),$KERNEL,$LABEL,$1,$v,$3"
  }

  emit kernel_version "$KERNEL" string
  emit cmdline "$CMDLINE" string
  emit cpu_governor "$GOV" string
  emit io_scheduler "$IOSCHED" string
  emit nproc "$(nproc)" count

  # --- BORE : présent ou non, actif ou non, réglages ---
  if [ -r /proc/sys/kernel/sched_bore ]; then
    emit bore_present 1 bool
    emit sched_bore "$(tr -d '[:space:]' < /proc/sys/kernel/sched_bore)" bool
    for t in sched_burst_cache_lifetime sched_burst_inherit_type \
             sched_burst_penalty_offset sched_burst_penalty_scale sched_burst_smoothness; do
      v=$(tr -d '[:space:]' < "/proc/sys/kernel/$t" 2>/dev/null)
      [ -n "${v:-}" ] && emit "$t" "$v" int
    done
  else
    emit bore_present 0 bool
  fi

  # --- Boot ---
  if command -v systemd-analyze >/dev/null 2>&1; then
    emit boot_total_s "$(systemd-analyze 2>/dev/null | awk '/^Startup finished/{print $3; exit}' | tr -d 's')" seconds
    emit kernel_boot_s "$(systemd-analyze 2>/dev/null | awk '/kernel/{gsub(/[a-z]/,"",$3); print $3; exit}')" seconds
  fi

  # --- Latence (cyclictest, priorité FIFO si autorisé) ---
  if command -v cyclictest >/dev/null 2>&1; then
    if [ "$(id -u)" = "0" ]; then
      lats=""
      for _ in $(seq 1 "$REPETITIONS"); do
        l=$(cyclictest -m -S -p 90 -i 1000 -l "$CYCLIC_LOOPS" 2>/dev/null \
              | grep -oiE '(max|lat_max)[[:space:]]*:?[[:space:]]*[0-9]+' | grep -oE '[0-9]+$' | tail -1)
        [ -n "${l:-}" ] && lats+="$l"$'\n'
      done
      emit cyclictest_max_lat "$(printf '%s' "$lats" | mediane)" us
      emit cyclictest_runs "$(printf '%s' "$lats" | grep -c .)" count
    else
      echo "cyclictest ignoré (besoin de root pour SCHED_FIFO)" >&2
    fi
  else
    echo "rt-tests non installé : pacman -S rt-tests" >&2
  fi

  # --- hackbench (charge 2 cœurs, durée = débit) ---
  if command -v hackbench >/dev/null 2>&1; then
    durs=""
    for _ in $(seq 1 "$REPETITIONS"); do
      T0=$(date +%s%N); hackbench -l 20000 >/dev/null 2>&1; T1=$(date +%s%N)
      durs+="$(( (T1-T0)/1000000 ))"$'\n'
    done
    emit hackbench_time_ms "$(printf '%s' "$durs" | mediane)" ms
    emit hackbench_runs "$(printf '%s' "$durs" | grep -c .)" count
  fi

  # --- Mémoire ---
  awk '/^MemTotal/ {t=$2} /^MemAvailable/ {a=$2} END {printf "mem_total_kb,%d,kb\nmem_available_kb,%d,kb\n", t, a}' /proc/meminfo | \
    while IFS=, read -r m v u; do emit "$m" "$v" "$u"; done
  emit vmlinuz_size "$(stat -c %s /boot/vmlinuz-* 2>/dev/null | tr '\n' ' ')" bytes
  emit modules_count "$(find "/usr/lib/modules/$KERNEL" -name '*.ko*' 2>/dev/null | wc -l)" count
  emit slab_reclaimable_kb "$(awk '/^SReclaimable/ {print $2}' /proc/meminfo)" kb

  # --- Charge CPU sur 2 cœurs (boucle 20 s, 2 threads) ---
  T0=$(date +%s%N)
  i=0
  while [ $i -lt 2 ]; do
    (timeout 20 sh -c 'while :; do :; done' &)
    i=$((i + 1))
  done
  sleep 21
  emit loadavg_1min "$(cut -d' ' -f1 /proc/loadavg)" load
  T1=$(date +%s%N)
  emit busy_wall_ms "$(( (T1-T0)/1000000 ))" ms

  # --- Fréquence CPU ---
  emit cpu0_freq_mhz "$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq 2>/dev/null | awk '{print $1/1000}' || echo NA)" mhz

  # --- Température (zones thermiques, une ligne par zone) ---
  for z in /sys/class/thermal/thermal_zone*; do
    [ -r "$z/temp" ] || continue
    nom=$(cat "$z/type" 2>/dev/null || basename "$z")
    emit "temp_${nom}_c" "$(awk -v t="$(cat "$z/temp")" 'BEGIN { printf "%.1f", t/1000 }')" celsius
  done

  # --- Consommation instantanée (batterie ou RAPL) ---
  if [ -r /sys/class/power_supply/BAT0/power_now ]; then
    emit conso_instant_w "$(awk -v p="$(cat /sys/class/power_supply/BAT0/power_now)" 'BEGIN { printf "%.3f", p/1000000 }')" W
  elif [ -r /sys/class/powercap/intel-rapl:0/energy_uj ]; then
    emit rapl_energy_uj "$(cat /sys/class/powercap/intel-rapl:0/energy_uj)" microjoules
  fi
} > "$OUT"

# cyclictest brut en complément (lisible, hors CSV)
if command -v cyclictest >/dev/null 2>&1 && [ "$(id -u)" = "0" ]; then
  {
    echo "--- cyclictest brut (dernier passage) ---"
    cyclictest -m -S -p 90 -i 1000 -l "$CYCLIC_LOOPS" 2>/dev/null | tail -3
  } >> "$OUT"
fi

echo "Résultats écrits dans $OUT"
column -s, -t "$OUT" 2>/dev/null | head -60 || cat "$OUT"
