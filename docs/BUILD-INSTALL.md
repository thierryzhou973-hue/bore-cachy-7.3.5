# Build & installation — sur la Lenovo V15 IGL (CachyOS)

Prérequis (une fois) :

```sh
sudo pacman -S base-devel git bc libelf pahole xxhash cpio  # + rt-tests pour les bancs
```

Build du paquet (dans ce dossier, sur la machine cible pour `-march=native` = goldmont-plus) :

```sh
makepkg -sri --noconfirm     # télécharge cachyos-7.3.5-2.tar.gz (sha256 vérifié), applique BORE, compile
```

Durée indicative sur le N4020 (2 cœurs) : **30 à 90 min** selon la config. `makepkg -sr` pour
reprendre sans re-télécharger.

Installation :

```sh
sudo pacman -U linux-cachyos-bore-n4020-7.3.5-1-x86_64.pkg.tar.zst   # installe noyau + modules + fichiers runtime
sudo mkinitcpio -p linux-cachyos-bore-n4020                          # initramfs DÉDIÉE (les autres noyaux intacts)
```

Ajout de l'entrée de boot (le noyau `linux-cachyos` existant reste en place, c'est le secours) :

- **GRUB** : `sudo grub-mkconfig -o /boot/grub/grub.cfg` (l'entrée « CachyOS Linux » d'origine reste).
- **systemd-boot / limine** : recopier le modèle d'une entrée existante avec
  `linux /vmlinuz-cachyos-bore-n4020` + `initrd /initramfs-cachyos-bore-n4020.img` et la même cmdline.

Cmdline : garder la tienne (`quiet nowatchdog splash rw mitigations=off preempt=full`).
Optionnel (documenté, non imposé) : `pcie_aspm=powersave` pour gagner un peu de conso PCIe.

Vérifications après le premier boot sur le nouveau noyau :

```sh
uname -r                                  # 7.3.5-cachyos-bore-n4020
zcat /proc/config.gz | grep -E 'SCHED_BORE|HZ=|NUMA|MQ_IOSCHED_DEFAULT_ADIOS|PREEMPT=' 
cat /sys/block/*/queue/scheduler          # adios par défaut
cat /proc/cmdline
```

Si quoi que ce soit cloche au boot : choisir l'ancienne entrée « CachyOS Linux » au bootloader
→ voir `docs/ROLLBACK.md`.
