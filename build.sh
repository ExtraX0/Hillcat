#!/bin/sh
set -e
cd "$(dirname "$0")/initramfs"
find . | cpio -o -H newc | gzip > ../initramfs.cpio.gz
