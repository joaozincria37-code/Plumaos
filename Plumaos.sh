name: Build PlumaOS ISO

on:
  workflow_dispatch:

permissions:
  contents: write

jobs:
  build-iso:
    runs-on: ubuntu-latest
    steps:
      - name: Baixar arquivos do repositório
        uses: actions/checkout@v4

      - name: Instalar ferramentas de remasterização
        run: |
          sudo apt-get update
          sudo apt-get install -y squashfs-tools xorriso isolinux wget p7zip-full

      - name: Baixar ISO oficial do Lubuntu 24.04
        run: |
          wget -q --show-progress https://ubuntu.com -O lubuntu.iso || \
          wget -q https://ubuntu.com -O lubuntu.iso

      - name: Extrair ISO e sistema de arquivos (SquashFS)
        run: |
          mkdir -p iso_extract squashfs_root
          sudo xorriso -osirrox on -indev lubuntu.iso -extract / iso_extract/
          sudo chmod -R u+w iso_extract/
          sudo unsquashfs -d squashfs_root iso_extract/casper/filesystem.squashfs

      - name: Executar plumaos.sh dentro do sistema (chroot)
        run: |
          sudo cp plumaos.sh squashfs_root/tmp/plumaos.sh
          sudo chmod +x squashfs_root/tmp/plumaos.sh
          sudo mount --bind /dev squashfs_root/dev
          sudo mount --bind /dev/pts squashfs_root/dev/pts
          sudo mount -t proc /proc squashfs_root/proc
          sudo mount -t sysfs /sys squashfs_root/sys
          sudo cp /etc/resolv.conf squashfs_root/etc/resolv.conf
          
          # Roda o script ignorando falhas de systemctl/grub típicos de ambiente chroot
          sudo chroot squashfs_root /bin/bash -c "DEBIAN_FRONTEND=noninteractive bash /tmp/plumaos.sh || true"
          
          sudo rm -f squashfs_root/tmp/plumaos.sh
          sudo umount -lf squashfs_root/dev/pts || true
          sudo umount -lf squashfs_root/dev || true
          sudo umount -lf squashfs_root/proc || true
          sudo umount -lf squashfs_root/sys || true

      - name: Reempacotar sistema e gerar PlumaOS.iso
        run: |
          sudo rm -f iso_extract/casper/filesystem.squashfs
          sudo mksquashfs squashfs_root iso_extract/casper/filesystem.squashfs -comp xz -b 1M
          printf $(sudo du -sx --block-size=1 squashfs_root | cut -f1) | sudo tee iso_extract/casper/filesystem.size
          
          # Extrai o setor de boot MBR da ISO original
          dd if=lubuntu.iso bs=1 count=432 of=mbr_boot.bin
          
          sudo xorriso -as mkisofs \
            -r -V "PlumaOS 24.04" \
            -o PlumaOS.iso \
            --grub2-mbr mbr_boot.bin \
            -partition_offset 16 \
            --mbr-force-bootable \
            -append_partition 2 28732ac11ff8d211ba4b00a0c93ec93b iso_extract/boot/grub/efi.img \
            -appended_part_as_gpt \
            -iso_mbr_part_type a2a0d0ebe5b9334487c068b6b72699c7 \
            -c '/boot.catalog' \
            -b '/boot/grub/i386-pc/eltorito.img' \
            -no-emul-boot -boot-load-size 4 -boot-info-table --grub2-boot-info \
            -eltorito-alt-boot \
            -e '--interval:appended_partition_2:::' \
            -no-emul-boot \
            iso_extract/

      - name: Publicar PlumaOS.iso na aba Releases
        uses: softprops/action-gh-release@v2
        with:
          tag_name: v1.0-${{ github.run_number }}
          name: PlumaOS v1.0 (Build ${{ github.run_number }})
          files: PlumaOS.iso
