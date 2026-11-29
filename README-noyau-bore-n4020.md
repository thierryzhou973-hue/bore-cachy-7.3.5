# bore-cachy-7.3.5 — noyau BORE CachyOS + optimisations Celeron N4020

Noyau **Linux 7.3.5** construit à partir de la release officielle **CachyOS `cachyos-7.3.5-2`**
+ le **patch BORE officiel CachyOS** (branche 7.3 de `cachyos/kernel-patches`) + la **config CachyOS
bore** + une **série de patchs N4020** (un commit git = une intention).

Cible : Lenovo V15 IGL, Celeron N4020 (Goldmont Plus, 2 cœurs/2 threads, 4 Mo L2, UHD 600, TDP 6 W).
Objectifs : latence et basse consommation. **Le démarrage n'est jamais mis en péril** :
le noyau s'installe à côté de `linux-cachyos` existant (voir `docs/ROLLBACK.md`).

## Contenu

```
PKGBUILD                          paquet reproductible (sha256 figés, olddefconfig à la build)
config                            config finale (évolution commit par commit, voir git log)
configs/
  config.cachyos-bore-7.3.6-base  config CachyOS bore amont (branche master, 7.3.x)
  cachy-defaults.ops              tweaks du PKGBUILD officiel linux-cachyos-bore (conservés tels quels)
  n4020/000X-*.ops                série N4020 : une intention par fichier (topologie, timer/preempt,
                                  compression zstd, I/O adios, power/GPU, allègement)
  config.bore-n4020-7.3.5         config finale résultante (12 849 lignes)
patches/
  vendor/0001-bore-cachy-7.3.patch  patch BORE officiel CachyOS (sha256 dans le PKGBUILD)
  series/                           série de patchs exportée (git format-patch, 1 patch = 1 commit)
files/                            modprobe.d (i915 FBC), sysctl.d, udev (ALPM SATA), preset mkinitcpio
docs/
  CONFIG-ANNOTATED.md             chaque option activée/désactivée + justification N4020
  BUILD-INSTALL.md                procédure de build et d'installation sur la V15 IGL
  ROLLBACK.md                     rollback garanti (entrée linux-cachyos conservée)
  BENCHMARKS.md                   protocole avant/après
benchmarks/bench.sh               bancs : cyclictest, hackbench, systemd-analyze, mémoire, charge 2 cœurs
build/                            scripts de génération/validation de la config (apply-config.sh,
                                  gen_series.sh, check_symbols.sh) — utilisés pour produire configs/
```

## Démarrage rapide (sur la V15 IGL)

```sh
sudo pacman -S base-devel git rt-tests
makepkg -sri --noconfirm
sudo pacman -U linux-cachyos-bore-n4020-7.3.5-1-x86_64.pkg.tar.zst
sudo mkinitcpio -p linux-cachyos-bore-n4020
sudo grub-mkconfig -o /boot/grub/grub.cfg    # l'entrée d'origine reste = secours
# reboot, choisir la nouvelle entrée ; sinon choisir l'ancienne (rollback instantané)
```

Voir `docs/BUILD-INSTALL.md`, `docs/ROLLBACK.md`, `docs/BENCHMARKS.md`, `docs/CONFIG-ANNOTATED.md`.

## Provenance

- Source : `https://github.com/CachyOS/linux/releases/download/cachyos-7.3.5-2/cachyos-7.3.5-2.tar.gz`
  (sha256 `bb22ad99…92e07`), Linux 7.3.5.
- Patch BORE : `cachyos/kernel-patches` branche 7.3, `sched/0001-bore-cachy.patch`
  (sha256 `d2eaa8e8…2173b4`), appliqué et vérifié (dry-run OK) sur l'arbre 7.3.5.
- Config amont : `CachyOS/linux-cachyos` branche master, `linux-cachyos-bore/config` (7.3.x).
- Aucun secret ni clé dans le dépôt. Aucune modification hors de ce dossier.

> État du projet, décisions et chronologie : dépôt séparé `memoire-partagee`.
