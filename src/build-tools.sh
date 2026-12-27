#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Builds the login program (wpa_supplicant), the SSH server (dropbear) and the small box programs.
# Tested on Ubuntu 24.04 with source packages enabled. Needs: gcc-arm-linux-gnueabihf make python3 dpkg-dev pkg-config bison flex git
set -e
SRC="$(cd "$(dirname "$0")" && pwd)"; OUT="$SRC/../stick/pandory_config/wifi"; [ -n "$2" ] && OUT="$(cd "$2" && pwd)"
W="${1:-/tmp/pandory-wifi-tools}"; mkdir -p "$W"; W="$(cd "$W" && pwd)"; cd "$W"
ls -d wpa-*/ > /dev/null 2>&1 || apt-get source wpa libnl3
[ -d dropbear ] || git clone --depth 1 -b DROPBEAR_2026.95 https://github.com/mkj/dropbear dropbear
A="-Os -march=armv7-a+vfpv4"
cd "$W"/libnl3-*/ 2> /dev/null || cd "$W"/libnl-*/
./configure --host=arm-linux-gnueabihf --prefix="$W/sys" --enable-static --disable-shared --disable-cli --disable-debug CFLAGS="$A -ffunction-sections -fdata-sections"
make -j"$(nproc)"; make install
cd "$W"/wpa-*/wpa_supplicant; cp "$SRC/wpa_supplicant.config" .config
PKG_CONFIG_LIBDIR="$W/sys/lib/pkgconfig" make -j"$(nproc)" CC=arm-linux-gnueabihf-gcc PKG_CONFIG="pkg-config --static" EXTRA_CFLAGS="$A -ffunction-sections -fdata-sections -w -I$W/sys/include/libnl3" \
    LDFLAGS="-static -Wl,--gc-sections -L$W/sys/lib" LIBS="-lnl-genl-3 -lnl-3 -lpthread -lm" wpa_supplicant
arm-linux-gnueabihf-strip -o "$OUT/wpa_supplicant" wpa_supplicant
cd "$W/dropbear"; grep -q BOX_KEYS src/svr-authpubkey.c || patch -p1 < "$SRC/dropbear-box.patch"
cp "$SRC/dropbear-localoptions.h" localoptions.h
./configure --host=arm-linux-gnueabihf --enable-static --enable-bundled-libtom --disable-zlib --disable-lastlog --disable-utmp --disable-wtmp --disable-pam --disable-harden CFLAGS="$A"
make -j"$(nproc)" PROGRAMS="dropbear dropbearkey scp"
for P in dropbear dropbearkey scp; do arm-linux-gnueabihf-strip -o "$OUT/$P" $P; done
sh "$SRC/build-web.sh" "$OUT"
echo "all tools built"
