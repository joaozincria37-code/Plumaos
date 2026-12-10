#!/usr/bin/env bash
# PlumaOS - variante leve do Lubuntu para notebooks com 4 GB RAM, 32 GB de disco e Intel Celeron.
# Uso: sudo bash plumaos.sh
# Testado para Lubuntu 22.04 / 24.04 (base Ubuntu/Debian).

set -u

if [ "$EUID" -ne 0 ]; then
  echo "Execute com sudo: sudo bash plumaos.sh"
  exit 1
fi

echo "==> [1/8] Atualizando o sistema"
apt update && apt -y full-upgrade

echo "==> [2/8] Removendo programas pesados ou desnecessários"
apt -y purge \
  thunderbird transmission-gtk transmission-qt \
  libreoffice-base* libreoffice-draw libreoffice-math \
  skanner-lite simple-scan \
  gnome-mines gnome-sudoku aisleriot \
  2>/dev/null || true

echo "==> [3/8] Instalando apps leves"
apt -y install \
  zram-tools preload \
  falkon mousepad ristretto atril \
  htop bleachbit \
  libreoffice-writer libreoffice-calc

echo "==> [3.5/8] Instalando a loja de aplicativos (Flathub)"
apt -y install flatpak
apt -y install plasma-discover-backend-flatpak 2>/dev/null || true
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || \
  echo "Aviso: não foi possível adicionar o Flathub agora. Rode depois: flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo"
# Exemplo de instalação pelo terminal: flatpak install flathub org.telegram.desktop
# Ou abra o app "Discover" no menu para navegar pela loja.

echo "==> [4/8] Ativando zram (memória comprimida)"
cat > /etc/default/zramswap <<'EOF'
ALGO=zstd
PERCENT=60
PRIORITY=100
EOF
systemctl enable --now zramswap.service 2>/dev/null || systemctl restart zramswap.service

echo "==> [5/8] Ajustes de memória e disco"
cat > /etc/sysctl.d/99-plumaos.conf <<'EOF'
vm.swappiness=100
vm.vfs_cache_pressure=50
vm.dirty_ratio=10
vm.dirty_background_ratio=5
EOF
sysctl --system >/dev/null

# TRIM semanal (ajuda SSD/eMMC a manter a velocidade)
systemctl enable --now fstrim.timer 2>/dev/null || true

# Limita o tamanho dos logs para não gastar espaço
mkdir -p /etc/systemd/journald.conf.d
cat > /etc/systemd/journald.conf.d/plumaos.conf <<'EOF'
[Journal]
SystemMaxUse=50M
EOF

echo "==> [6/8] Desativando serviços que quase ninguém usa"
for svc in bluetooth.service cups.service cups-browsed.service ModemManager.service avahi-daemon.service; do
  systemctl disable --now "$svc" 2>/dev/null || true
done
# Se você usa Bluetooth ou impressora, reative com: sudo systemctl enable --now bluetooth cups

echo "==> [7/8] Boot mais rápido"
sed -i 's/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=2/' /etc/default/grub
sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT=.*/GRUB_CMDLINE_LINUX_DEFAULT="quiet mitigations=off"/' /etc/default/grub
update-grub 2>/dev/null || true
systemctl disable --now NetworkManager-wait-online.service 2>/dev/null || true

echo "==> [8/8] Limpeza final"
apt -y autoremove --purge
apt -y clean
journalctl --vacuum-size=50M >/dev/null 2>&1 || true

# Identidade da variante
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="PlumaOS (base Lubuntu)"/' /etc/os-release 2>/dev/null || true

echo
echo "Pronto! Reinicie o notebook: sudo reboot"
echo "Dica: no navegador, use poucas abas e evite muitas extensões."
