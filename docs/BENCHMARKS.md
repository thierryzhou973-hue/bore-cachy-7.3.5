# Bancs avant / après — protocole

Objectif : mesurer le gain du noyau `7.3.5-cachyos-bore-n4020` par rapport au `linux-cachyos-bore 7.3.5-2` d'origine, **sur la machine** (les chiffres ne sont pas produits à distance).

## Protocole (important pour la comparabilité)

1. Machine **sur secteur**, luminosité fixe, Wi-Fi idem, mêmes services.
2. Même cmdline (`preempt=full` des deux côtés), gouverneur `schedutil` des deux côtés.
3. 3 boots minimum par noyau ; on garde la médiane.
4. Paquets : `sudo pacman -S rt-tests` (cyclictest, hackbench).

## Exécution

```sh
# sur le noyau d'origine (linux-cachyos-bore 7.3.5-2) :
sudo ./bench.sh avant
# boot sur le nouveau noyau, puis :
sudo ./bench.sh apres
```

`bench.sh` écrit `bench-<label>-<date>.csv` avec : version du noyau, cmdline, gouverneur,
ordonnanceur I/O, `systemd-analyze` (boot total/kernel), **latence max cyclictest** (prio 90,
200k itérations — métrique clé), durée hackbench, `MemTotal`/`MemAvailable`, taille du vmlinuz,
nombre de modules, `SReclaimable`, loadavg sous charge 2 threads, fréquence CPU.

## Grille de comparaison (à remplir)

| Métrique | avant (7.3.5-2 stock) | après (bore-n4020) | unité |
|---|---|---|---|
| boot total (systemd-analyze) | | | s |
| boot kernel | | | s |
| cyclictest latence max | | | µs |
| hackbench (20000 loops) | | | ms |
| MemAvailable au boot (bureau ouvert) | | | ko |
| taille vmlinuz | | | octets |
| loadavg sous charge 2 cœurs | | | |
| conso batterie (optionnel, 1 h usage bureautique) | | | %/h |

## Ce qu'on attend qualitativement sur N4020

- Latence max cyclictest : stable ou en baisse (BORE + PREEMPT full + HZ 1000 + pas de NUMA/SMT).
- Boot : légèrement plus rapide (vmlinuz zstd-only, moins de code NUMA/SMT/virtio).
- RAM au boot : −20 à −80 Mo (KALLSYMS_ALL off, NR_CPUS=8, pas de NUMA).
- Conso : en baisse au repos (RC6 i915 par défaut en 7.3.5 + FBC forcée, ALPM SATA, autosuspend USB).
