# Bancs avant / après — protocole

Objectif : mesurer le gain du noyau `7.3.5-cachyos-bore-n4020` par rapport au `linux-cachyos-bore 7.3.5-2` d'origine, **sur la machine** (les chiffres ne sont pas produits à distance).

Trois outils, trois questions :

| Question | Outil |
|---|---|
| Le nouveau noyau est-il meilleur que l'ancien ? | `benchmarks/bench.sh` + `outils/comparer-benchs.sh` |
| BORE apporte-t-il quelque chose **sur ce noyau** ? | `outils/mesure-bore.sh` |
| La consommation au repos baisse-t-elle ? | `outils/mesure-gains-noyau.sh` |

## Protocole (important pour la comparabilité)

1. Machine **sur secteur**, luminosité fixe, Wi-Fi idem, mêmes services.
2. Même cmdline (`preempt=full` des deux côtés), gouverneur `schedutil` des deux côtés.
3. 3 boots minimum par noyau ; on garde la médiane.
4. Paquets : `sudo pacman -S rt-tests` (cyclictest, hackbench).

## 1. Noyau contre noyau

```sh
# sur le noyau d'origine (linux-cachyos-bore 7.3.5-2) :
sudo ./bench.sh avant
# boot sur le nouveau noyau, puis :
sudo ./bench.sh apres

# comparaison, avec écarts et verdict par métrique :
bash outils/comparer-benchs.sh bench-avant-*.csv bench-apres-*.csv
bash outils/comparer-benchs.sh --markdown bench-avant-*.csv bench-apres-*.csv > tableau.md
bash outils/comparer-benchs.sh --strict   bench-avant-*.csv bench-apres-*.csv   # 1 si régression
```

`bench.sh` (v2) écrit `bench-<label>-<date>.csv` avec : version du noyau, cmdline, gouverneur,
ordonnanceur I/O, **présence et état de BORE** (`bore_present`, `sched_bore`, les cinq
`sched_burst_*`), `systemd-analyze` (boot total/kernel), **latence max cyclictest**
(prio 90, 200k itérations, `REPETITIONS` passages, **médiane**), durée hackbench (médiane),
`MemTotal`/`MemAvailable`, taille du vmlinuz, nombre de modules, `SReclaimable`, loadavg sous
charge 2 threads, fréquence CPU, **température par zone thermique** et **consommation
instantanée** (batterie ou RAPL).

`comparer-benchs.sh` lit deux CSV et affiche, par métrique numérique : valeur avant, valeur
après, écart, pourcentage et verdict (`gain`, `stable`, `REGRESSION`). Le sens de lecture est
« plus bas = mieux » sauf pour la mémoire disponible et la fréquence. Les lignes non
numériques (cmdline, version du noyau) sont ignorées.

## 2. BORE contre pas BORE, sur le même noyau

C'est la mesure qui manquait : jusqu'ici le dépôt pouvait prouver que BORE est **compilé**,
pas qu'il **gagne**. BORE se règle à chaud, donc la comparaison se fait sans reboot.

```sh
sudo bash outils/mesure-bore.sh                      # 3 répétitions alternées 0/1
REPETITIONS=5 DUREE=20 sudo bash outils/mesure-bore.sh
```

Le script alterne `sched_bore=0` et `sched_bore=1` sous une charge identique (un processus
occupé par cœur), mesure à chaque fois la latence max cyclictest, une sonde de réveil
(200 sommeils de 1 ms) et le débit hackbench, puis compare les **médianes**. Il restaure
toujours la valeur d'origine.

Verdicts possibles :

| Verdict | Condition |
|---|---|
| `BORE RECOMMANDÉ` | la latence gagne ≥ `SEUIL_PCT` % (5 %) **et** le débit ne régresse pas de plus de `TOLERANCE_PCT` % (10 %) |
| `PAS DE GAIN MESURABLE` | la latence ne gagne pas le seuil |
| `BORE DÉFAVORABLE` | le débit régresse au-delà de la tolérance |
| `INDÉTERMINÉ` | aucune sonde de latence exploitable (ni cyclictest, ni sonde de réveil) |

Si `/proc/sys/kernel/sched_bore` est absent, le script sort en code 3 : BORE n'est pas compilé
dans ce noyau, il n'y a rien à mesurer.

## 3. Consommation au repos

```sh
sudo bash outils/mesure-gains-noyau.sh        # ASPM powersupersave, seuil 0,20 W, retour arrière auto
DUREE=120 bash outils/mesure-gains-noyau.sh    # variante courte
```

## 4. Vérifier les outils avant de s'en servir

```sh
bash outils/auto-test-outils.sh
```

Tout se joue sur des données simulées (faux sysctl, faux cyclictest, faux hackbench, faux CSV) :
aucun réglage réel n'est modifié. Huit cas sont vérifiés — recommandation BORE, restauration de
la valeur d'origine, détection d'une régression de débit, noyau sans BORE, verdicts du
comparateur, ignorance des métriques non numériques, sortie `--strict`, validité du CSV de
`bench.sh`.

## Grille de comparaison (à remplir avec les chiffres réels)

| Métrique | avant (7.3.5-2 stock) | après (bore-n4020) | unité |
|---|---|---|---|
| boot total (systemd-analyze) | | | s |
| boot kernel | | | s |
| cyclictest latence max (médiane) | | | µs |
| hackbench (20000 loops, médiane) | | | ms |
| MemAvailable au boot (bureau ouvert) | | | ko |
| taille vmlinuz | | | octets |
| loadavg sous charge 2 cœurs | | | |
| température au repos | | | °C |
| conso batterie (optionnel, 1 h usage bureautique) | | | %/h |

## Ce qu'on attend qualitativement sur N4020

Ce sont des **attentes**, pas des résultats. Tant que la grille ci-dessus est vide, rien n'est
démontré.

- Latence max cyclictest : stable ou en baisse (BORE + PREEMPT full + HZ 1000 + pas de NUMA/SMT).
- Boot : légèrement plus rapide (vmlinuz zstd-only, moins de code NUMA/SMT/virtio).
- RAM au boot : −20 à −80 Mo (KALLSYMS_ALL off, NR_CPUS=8, pas de NUMA).
- Conso : en baisse au repos (RC6 i915 par défaut en 7.3.5 + FBC forcée, ALPM SATA, autosuspend USB).

## Ce qui a changé dans `bench.sh` (v2, 05/12/2026)

- **Bug de parsing** : la sortie réelle de cyclictest écrit `Max:`, l'ancienne version
  cherchait `max` en minuscules et renvoyait `NA` en silence — la métrique clé n'était
  probablement jamais remplie.
- **Bug de syntaxe** : la boucle de charge (`(timeout 20 … &) i=$((i+1))`) ne compilait pas
  en bash ; le script était déclaré `#!/bin/sh` et passait par un shell plus tolérant.
- **Bloc mort** : un premier passage cyclictest écrivait dans `$OUT.tmp`, fichier supprimé
  juste après.
- **Valeurs vides** : `emit` remplace désormais une valeur vide par `NA`, sinon le CSV
  devient ambigu à la relecture.
- **Répétitions** : latence et débit sont mesurés `REPETITIONS` fois (3 par défaut), médiane
  retenue — le maximum d'un seul passage est dominé par un pic isolé, pas par le noyau.
