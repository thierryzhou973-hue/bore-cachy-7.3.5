# Rollback garanti

Le paquet `linux-cachyos-bore-n4020` s'installe **à côté** de `linux-cachyos` / `linux-cachyos-bore`
existants : noms de fichiers distincts (`/boot/vmlinuz-cachyos-bore-n4020`,
`/usr/lib/modules/7.3.5-cachyos-bore-n4020/`, preset mkinitcpio dédié). Rien n'est écrasé.

## Rollback immédiat (au boot)

1. Au menu du bootloader, choisir l'entrée d'origine (ex. « CachyOS Linux » / l'entrée `linux-cachyos`).
2. Le système démarre exactement comme avant. Aucun changement de cmdline, aucune suppression.

## Rollback complet (quand tu es sûr)

```sh
sudo pacman -R linux-cachyos-bore-n4020 linux-cachyos-bore-n4020-headers
sudo rm -f /boot/vmlinuz-cachyos-bore-n4020 /boot/initramfs-cachyos-bore-n4020.img
sudo mkinitcpio -P            # régénère les initramfs des noyaux restants (optionnel)
sudo grub-mkconfig -o /boot/grub/grub.cfg   # si GRUB
```

Le noyau `linux-cachyos 7.3.5-2` (et/ou `linux-cachyos-bore 7.3.5-2`) reste installé tant que
tu ne le désinstalles pas explicitement : c'est l'entrée de secours permanente.

## Pourquoi le démarrage ne peut pas être cassé par ce paquet

- Nom de noyau distinct, aucun fichier existant modifié ou supprimé.
- `mkinitcpio -p linux-cachyos-bore-n4020` ne touche pas aux initramfs des autres noyaux.
- Le paquet ne lance aucune commande de bootloader (pas de `grub-mkconfig` automatique).
- `CONFIG_CMDLINE` n'est PAS utilisé : la cmdline vient du bootloader, comme avant.
