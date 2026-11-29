# PKGBUILD reproductible — noyau Linux 7.3.5 BORE CachyOS + optimisations Celeron N4020
# Base exacte : release officielle CachyOS "cachyos-7.3.5-2" (Linux 7.3.5)
#               + patch BORE officiel CachyOS (kernel-patches, branche 7.3)
#               + config CachyOS bore + série N4020 (voir configs/n4020/*.ops et docs/CONFIG-ANNOTATED.md)
# Cible : Lenovo V15 IGL, Celeron N4020 (Goldmont Plus, 2 cœurs / 2 threads, 4 Mo L2, UHD 600, TDP 6 W)
# Licence : GPL-2.0-only

pkgbase=linux-cachyos-bore-n4020
pkgname=("$pkgbase" "$pkgbase-headers")
_major=7.3
pkgver=7.3.5
pkgrel=1
_srcname=cachyos-${_major}.${pkgver}-2
pkgdesc='Linux 7.3.5 BORE (CachyOS) + optimisations Celeron N4020 : latence et basse consommation'
arch=('x86_64')
url='https://github.com/CachyOS/linux-cachyos'
license=('GPL-2.0-only')
makedepends=(
  bc cpio gettext glibc libelf openssl pahole perl python
  tar xxhash xz zlib zstd git
)
options=('!strip' '!debug')   # !debug : on fournit notre propre DEBUG_INFO_NONE ; !strip : debuginfo utile en cas de souci
source=(
  "https://github.com/CachyOS/linux/releases/download/${_srcname}/${_srcname}.tar.gz"
  '0001-bore-cachy-7.3.patch'   # patch BORE officiel CachyOS, branche 7.3 de cachyos/kernel-patches (vendored)
  'config'                       # config finale = config CachyOS bore + tweaks + série N4020 (voir git log)
)
sha256sums=(
  'bb22ad99e1042fae883bab71366f8339367b74c045004fe92ad4923339092e07'  # cachyos-7.3.5-2.tar.gz (release officielle CachyOS/linux)
  'd2eaa8e8dbf1f56bfb304f8b437a7dc30a65408f90a93701367baf8adc2173b4'  # 0001-bore-cachy-7.3.patch
  '74fe11769f08f5276a55aa8fe6addc2f73711c878eb0e9bf90f578ee585ab7b2'  # config (finale, normalisée)
)

# Construction reproductible : empreinte figée si SOURCE_DATE_EPOCH est posé
export KBUILD_BUILD_HOST=cachyos
export KBUILD_BUILD_USER="$pkgbase"
export KBUILD_BUILD_TIMESTAMP="$(date -Ru${SOURCE_DATE_EPOCH:+d @$SOURCE_DATE_EPOCH})"

prepare() {
  cd "$_srcname"

  # Nom de version distinct : AUCUN risque de collision avec linux-cachyos installé
  echo '-cachyos-bore-n4020' > localversion.10-pkgname

  # Patch BORE officiel (scheduler Burst-Oriented Response Enhancer, variante CachyOS)
  echo 'Applying 0001-bore-cachy-7.3.patch...'
  patch -Np1 < "$srcdir/0001-bore-cachy-7.3.patch"

  # Config : on part de la config finale du dépôt, puis on normalise contre l'arbre 7.3.5
  cp "$srcdir/config" .config
  echo 'Normalizing config (olddefconfig)...'
  make ARCH=x86_64 olddefconfig
}

build() {
  cd "$_srcname"
  # -march=native par défaut (X86_NATIVE_CPU=y) : sur le N4020, gcc détecte goldmont-plus
  make -j"$(nproc)" all
}

package_linux-cachyos-bore-n4020() {
  cd "$_srcname"
  local kernver
  kernver="$(make -s kernelrelease)"

  echo "Installing boot image (nom distinct, l'ancien noyau est intact)..."
  install -Dm644 arch/x86/boot/bzImage "$pkgdir/boot/vmlinuz-cachyos-bore-n4020"

  echo 'Installing modules...'
  make INSTALL_MOD_PATH="$pkgdir" modules_install

  # Symlinks pratiques
  ln -s "/boot/vmlinuz-cachyos-bore-n4020" "$pkgdir/usr/lib/modules/$kernver/vmlinuz" 2>/dev/null || true

  # En-têtes (pour DKMS éventuel) — installation standard
  echo 'Installing headers...'
  make headers_install INSTALL_HDR_PATH="$pkgdir/usr"
  install -Dt "$pkgdir/usr/lib/modules/$kernver/build" -m644 .config Makefile Module.symvers System.map
  cp -r --parents -t "$pkgdir/usr/lib/modules/$kernver/build" scripts include Kconfig arch/Kconfig 2>/dev/null || true

  # Fichiers runtime N4020 (voir docs/CONFIG-ANNOTATED.md pour les justifications)
  install -Dm644 "$srcdir/99-i915-n4020.conf"            "$pkgdir/usr/lib/modprobe.d/99-i915-n4020.conf"
  install -Dm644 "$srcdir/99-n4020-sysctl.conf"           "$pkgdir/etc/sysctl.d/99-n4020.conf"
  install -Dm644 "$srcdir/99-n4020-sata-alpm.rules"       "$pkgdir/etc/udev/rules.d/99-n4020-sata-alpm.rules"

  # Preset mkinitcpio dédié : génère l'initramfs SANS toucher aux autres noyaux
  install -Dm644 "$srcdir/linux-cachyos-bore-n4020.preset" "$pkgdir/etc/mkinitcpio.d/linux-cachyos-bore-n4020.preset"

  # On NE touche PAS au bootloader : l'entrée existante linux-cachyos reste la secours (voir docs/ROLLBACK.md)
  rm -f "$pkgdir/usr/lib/modules/$kernver/build/vmlinux" 2>/dev/null || true
}

package_linux-cachyos-bore-n4020-headers() {
  pkgdesc="Headers and scripts for building modules for $pkgbase"
  cd "$_srcname"
  local kernver
  kernver="$(make -s kernelrelease)"
  make headers_install INSTALL_HDR_PATH="$pkgdir/usr"
  install -Dt "$pkgdir/usr/lib/modules/$kernver/build" -m644 .config Makefile Module.symvers System.map
  cp -r --parents -t "$pkgdir/usr/lib/modules/$kernver/build" scripts include Kconfig arch/Kconfig 2>/dev/null || true
}
