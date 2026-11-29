#!/bin/sh
# bench.sh — bancs avant/après pour le noyau BORE N4020 (Lenovo V15 IGL, Celeron N4020 2C/2T)
# Usage : sudo ./bench.sh <label>     ex: sudo ./bench.sh avant   (noyau linux-cachyos stock)
#                                        sudo ./bench.sh apres   (noyau linux-cachyos-bore-n4020)
# Produit : bench-<label>-<date>.csv (metrics) + affichage console.
# Paquets utiles sur CachyOS : rt-tests (cyclictest, hackbench), systemd, procps-ng, bc.
set -u
LABEL="${1:-run}"
OUT="bench-${LABEL}-$(date +%Y%m%d-%H%M%S).csv"
KERNEL="$(uname -r)"
CMDLINE="$(cat /proc/cmdline)"
GOV="$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || echo n/a)"
IOSCHED="$(cat /sys/block/$(ls /sys/block | grep -E '^(nvme|mmc|sd)' | head -1)/queue/scheduler 2>/dev/null | tr -d '[]' || echo n/a)"

{
  echo "date,kernel,label,metric,value,unit"
  emit() { echo "$(date -Iseconds),$KERNEL,$LABEL,$1,$2,$3"; }

  emit kernel_version "$KERNEL" string
  emit cmdline "$CMDLINE" string
  emit cpu_governor "$GOV" string
  emit io_scheduler "$IOSCHED" string
  emit nproc "$(nproc)" count

  # --- Boot ---
  if command -v systemd-analyze >/dev/null 2>&1; then
    emit boot_total_s "$(systemd-analyze 2>/dev/null | awk '/^Startup finished/{print $3" "$4; exit}' | tr -d 's' )" seconds_raw
    systemd-analyze 2>/dev/null | awk '/^Startup finished/{print "startup: kernel="$3" userspace="$5" total="$7" "$8}'
    emit kernel_boot_s "$(systemd-analyze 2>/dev/null | awk '/kernel/{gsub(/[a-z]/,"",$3); print $3; exit}')" seconds
  fi

  # --- Latence (cyclictest, priorité FIFO si autorisé) ---
  if command -v cyclictest >/dev/null 2>&1; then
    if [ "$(id -u)" = "0" ]; then
      # 200k itérations à 1 ms, prio 90 : latence max = métrique clé sur 2 cœurs
      cyclictest -m -S -p 90 -i 1000 -l 200000 2>/dev/null | tail -1 | \
        awk -v e="emit" -v k="$KERNEL" -v L="$LABEL" '
          /Lat max/ {
            # format: "Lat max: %d us" (varie selon version) — on prend le dernier nombre avant "us"
            for (i=1;i<=NF;i++) if ($i=="max:" || $i=="max") {v=$(i+1); gsub(/[^0-9]/,"",v); print "cyclictest_max_lat,"v",us"}
          }' >> "$OUT.tmp" 2>/dev/null || true
      # version robuste : réécrire proprement
      LAT=$(cyclictest -m -S -p 90 -i 1000 -l 200000 2>/dev/null | grep -oE "max[[:space:]]*[:]?[[:space:]]*[0-9]+" | grep -oE "[0-9]+$" | tail -1)
      emit cyclictest_max_lat "${LAT:-NA}" us
    else
      echo "cyclictest ignoré (besoin de root pour SCHED_FIFO)" >&2
    fi
  else
    echo "rt-tests non installé : pacman -S rt-tests" >&2
  fi

  # --- hackbench (charge 2 cœurs, latence implicite via durée) ---
  if command -v hackbench >/dev/null 2>&1; then
    T0=$(date +%s%N)
    hackbench -l 20000 >/dev/null 2>&1
    T1=$(date +%s%N)
    emit hackbench_time_ms "$(( (T1-T0)/1000000 ))" ms
  fi

  # --- Mémoire ---
  awk '/^MemTotal/ {t=$2} /^MemAvailable/ {a=$2} END {printf "mem_total_kb,%d,kb\nmem_available_kb,%d,kb\n", t, a}' /proc/meminfo | \
    while IFS=, read -r m v u; do emit "$m" "$v" "$u"; done
  emit vmlinuz_size "$(stat -c %s /boot/vmlinuz-* 2>/dev/null | tr '\n' ' ')" bytes
  emit modules_count "$(find /usr/lib/modules/$KERNEL -name '*.ko*' 2>/dev/null | wc -l)" count
  emit slab_reclaimable_kb "$(awk '/^SReclaimable/ {print $2}' /proc/meminfo)" kb

  # --- Charge CPU sur 2 cœurs (boucle 20 s, 2 threads) ---
  T0=$(date +%s%N)
  i=0; while [ $i -lt 2 ]; do (timeout 20 sh -c 'while :; do :; done' &) i=$((i+1)); done
  sleep 21
  emit loadavg_1min "$(cut -d' ' -f1 /proc/loadavg)" load
  T1=$(date +%s%N)
  emit busy_wall_ms "$(( (T1-T0)/1000000 ))" ms

  # --- Fréquence CPU (si intel_pstate) ---
  emit cpu0_freq_mhz "$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq 2>/dev/null | awk '{print $1/1000}' || echo NA)" mhz
} > "$OUT"

# cyclictest brut en complément (ligne séparée lisible)
if command -v cyclictest >/dev/null 2>&1 && [ "$(id -u)" = "0" ]; then
  echo "--- cyclictest brut ---" >> "$OUT"
  cyclictest -m -S -p 90 -i 1000 -l 200000 2>/dev/null | tail -3 >> "$OUT"
fi

rm -f "$OUT.tmp"
echo "Résultats écrits dans $OUT"
column -s, -t "$OUT" 2>/dev/null | head -40 || cat "$OUT"
