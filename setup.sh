#!/bin/sh

echo "=== Hillcat Linux: setup.sh ==="

#---Проверка на Arch (Увы, я не собираюсь писать под другие пакетные менеджеры)---
if ! command -v pacman >/dev/null 2>&1; then
 echo "Нет pacman. Этот скрипт для Arch Linux." >&2
 exit 1
fi

echo "[1/5] Установка зависимостей..."
sudo pacman -S --needed --noconfirm qemu cpio e2fsprogs libarchive squashfs-tools curl

#---Определение папки проекта---
HILLCAT_DIR="$(cd "$(dirname "$0")" && pwd)"
echo "Определена папка проекта: $HILLCAT_DIR"
cd "$HILLCAT_DIR"

#---Создание структуры папок---
echo "[2/5] Создание структуры папок..."
mkdir -p initramfs
cd initramfs
mkdir -p bin lib/modules etc proc sys dev tmp mnt

#---Скачивание и извлечение ядра---
ALPINE_VER="3.25.1"
ALPINE_ISO="alpine-virt-${ALPINE_VER}-x86_64.iso"
ALPINE_URL="https://dl-cdn.alpinelinux.org/alpine/v3.25/releases/x86_64/${ALPINE_ISO}"

echo "[3/5] Подготовка ядраб модулей и Busybox..."

cd .. #Переход в папку проекта, так как до этого входили в initramfs

if [ ! -f vmlinuz-virt ] || [ ! -d initramfs/lib/modules ] || [ ! -x initramfs/bin/busybox ]; then
 if [ ! -f "$ALPINE_ISO" ]; then
  echo "Скачивание $ALPINE_URL"
  curl -fSL -o "$ALPINE_ISO" "$ALPINE_URL"
 fi
 
 TMP_EXTRACT="$(mktemp -d)"
 trap 'rm -rf "$TMP_EXTRACT"' EXIT   # удалить временную папку при выходе из скрипта

 
 echo "Извлечение файлов из образа..."
 bsdtar -x -f "$ALPINE_ISO" -C "$TMP_EXTRACT" boot/vmlinuz-virt boot/initramfs boot/modloop-virt

 cp "$TMP_EXTRACT/boot/vmlinuz-virt" "$HILLCAT_DIR/vmlinuz-virt"

 echo "Распаковка initramfs для извлечения Busybox..."
 mkdir -p "$TMP_EXTRACT/initramfs-alpine"
  ( cd "$TMP_EXTRACT/initramfs-alpine" && gzip -dc "$TMP_EXTRACT/boot/initramfs-virt" | cpio -id --quiet )
 cp "$TMP_EXTRACT/initramfs-alpine/bin/busybox" "$HILLCAT_DIR/initramfs/bin/busybox"
 chmod +x "$HILLCAT_DIR/initramfs/bin/busybox"

 echo "Распаковка modloop для извлечения модулей..."
 unsquashfs -d "$TMP_EXTRACT/modloop-alpine" "$TMP_EXTRACT/boot/modloop-virt" >/dev/null
 cp -r "$TMP_EXTRACT/modlooop-alpine/modules/"* "$HILLCAT_DIR/initramfs/lib/modules/"
else
 echo "Файлы уже есть, пропуск."
fi

#---Создание образа диска, если нет---
echo "[4/5] Подготовка образа диска..."
if [ ! -f data.img ]; then
 qemu-img create -f raw data.img 512M
 mkfs.ext4 -F data.img
 e2label data.img hillcat_data #Метка
else
 echo "data.img уже готов, пропуск."
fi

#---Готово---
echo "[5/5] Готово!"
echo ""
echo "Чтобы собрать образ и запустить:"
echo "  $HILLCAT_DIR/build.sh"
echo "  qemu-system-x86_64 -m 512M \\"
echo "    -kernel $HILLCAT_DIR/vmlinuz-virt \\"
echo "    -initrd $HILLCAT_DIR/initramfs.cpio.gz \\"
echo "    -drive file=$HILLCAT_DIR/data.img,format=raw,if=virtio \\"
echo "    -append \"console=ttyS0\" -nographic"
