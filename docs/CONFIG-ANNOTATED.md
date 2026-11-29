# Config annotée — noyau BORE N4020 (Linux 7.3.5, base `cachyos-7.3.5-2`)

Cible : **Lenovo V15 IGL — Celeron N4020** (Goldmont Plus, **2 cœurs / 2 threads**, 4 Mo L2,
iGPU **UHD 600** Gen9.5, **TDP 6 W**, 4 Go de RAM). Objectifs : **latence** + **basse consommation**.

Deux couches :

1. **Couche CachyOS conservée intégralement** (`configs/cachy-defaults.ops`, reproduit du PKGBUILD
   officiel `linux-cachyos-bore`) : `CACHY=y`, `SCHED_BORE=y` (patch BORE officiel appliqué),
   `HZ_1000`, `NO_HZ_FULL`, `PREEMPT` full (dynamique, `preempt=full` au boot), `-O3`,
   THP `always`, zstd (noyau/initramfs/modules), `DRM_PANIC` QR code, `X86_NATIVE_CPU`
   (sur le N4020, gcc natif détecte `goldmont-plus`).
2. **Couche N4020** (`configs/n4020/*.ops`, un fichier = une intention = un commit git) :

| # | Option | Valeur | Justification N4020 |
|---|--------|--------|---------------------|
| 0001 | `NUMA`, `X86_64_ACPI_NUMA`, `AMD_NUMA`, `NUMA_BALANCING*` | off | UMA 2 cœurs : pas de nœuds NUMA, moins de structures et de scans mémoire |
| 0001 | `SCHED_SMT` | off | pas d'Hyper-Threading sur Goldmont Plus : pas de topologie SMT à gérer |
| 0001 | `NR_CPUS` | 8 (au lieu de 8192), `MAXSMP` off | tableaux per-CPU dimensionnés pour 2 cœurs réels, empreinte boot réduite |
| 0002 | `HZ_1000` + `HZ=1000`, `PREEMPT`, `HIGH_RES_TIMERS` | on | latence d'ordonnancement et de timers la plus basse (tick 1 ms) |
| 0002 | `PREEMPT_NONE/VOLUNTARY/LAZY` | off | préemption complète figée (le cmdline `preempt=full` reste prioritaire) |
| 0003 | `KERNEL_ZSTD`, `RD_ZSTD`, `MODULE_COMPRESS_ZSTD` seuls | on | zstd = meilleur compromis vitesse/taille ; on retire gzip/xz/lzma/lzo/lz4 (démarrage plus rapide sur 2 cœurs, vmlinuz plus petit) |
| 0004 | `MQ_IOSCHED_ADIOS=y` + `MQ_IOSCHED_DEFAULT_ADIOS=y` | on | **adios en ordonnanceur par défaut** (présent dans l'arbre 7.3) : contrôle de latence adaptatif, idéal eMMC/NVMe entrée de gamme |
| 0004 | `IOSCHED_BFQ=y`, `BFQ_GROUP_IOSCHED=y` | on | conservé de CachyOS : latence interactive (bureau) |
| 0005 | `USB_AUTOSUSPEND_DELAY=10` | 10 s | moins de cycles veille/réveil USB = moins de piques de latence (au prix d'un peu de conso) |
| 0005 | `XEN`, `HYPERVISOR_GUEST` | off | machine physique : économie de code et de temps de boot |
| 0005 | `DRM_I915=m`, `X86_INTEL_PSTATE`, `CPU_FREQ_DEFAULT_GOV_SCHEDUTIL`, `CPU_IDLE`, `INTEL_IDLE` | conservés | UHD 600 + gestion d'énergie Intel ; `schedutil` déjà le défaut (cohérent avec ta cmdline) |
| 0006 | `KALLSYMS_ALL` off (`KALLSYMS` on) | | −1 à 3 Mo de RAM au boot sur une machine à 4 Go |
| 0006 | `DEBUG_INFO_NONE` | on | build plus rapide, vmlinuz plus petit ; debug symboles retirés |
| 0006 | `RCU_NOCB_CPU` | off | avec 2 cœurs il n'y a pas de cœur « spare » pour décharger RCU : nohz forcé pénaliserait la latence |
| 0006 | `VIRTIO*` | off | machine physique, pas de virtualisation invité |
| 0006 | `NET_VENDOR_INTEL`, `E1000/E1000E/IGB/IGC` | off | la V15 IGL est en Realtek : Ethernet **r8169**, Wi-Fi **RTL8821CE via `RTW88_8821CE=m`** (dans l'arbre) |

Conservés tels quels (CachyOS + matériels V15 IGL) : `SCHED_BORE`, `CACHY`, `PREEMPT_DYNAMIC`,
`NO_HZ_FULL`, `SCHED_AUTOGROUP`, `UCLAMP_TASK`, `ENERGY_MODEL`, `MICROCODE` (microcode Intel utile
même avec `mitigations=off`), `SATA_AHCI`, `MMC_SDHCI` (eMMC/SD), `BLK_DEV_NVME`, `EXT4_FS`,
`SND_HDA_INTEL` + `SND_HDA_CODEC_REALTEK`, `I2C_I801`, `BT`/`BT_HCIUSB`, `MODULE_SIG` (non forcé),
`SECURITY_LOCKDOWN_LSM`, `IKCONFIG` (`/proc/config.gz` utile pour vérifier), `DEBUG_KERNEL`.

Fichiers runtime livrés par le paquet (voir `files/`) :

- `modprobe.d/99-i915-n4020.conf` : `options i915 enable_fbc=1` (compression framebuffer, économie
  d'énergie ; en 7.3.5 le **RC6 est actif par défaut**, plus de paramètre `enable_rc6`).
- `sysctl.d/99-n4020.conf` : `vm.swappiness=10`, ratios dirty plus doux, `vfs_cache_pressure=50`,
  `kernel.nmi_watchdog=0`, `net.core.default_qdisc=fq`.
- `udev/rules.d/99-n4020-sata-alpm.rules` : ALPM SATA en `med_power_with_dipm` (économie disque sans
  latence de réveil agressive).

La config finale normalisée est `configs/config.bore-n4020-7.3.5` (12 849 lignes) ; le PKGBUILD
part de la `config` du dépôt et lance `make olddefconfig` sur l'arbre 7.3.5 pour normaliser.
