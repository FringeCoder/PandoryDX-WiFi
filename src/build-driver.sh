#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Builds the kernel modules for the box: cfg80211 (from the kernel) and the AIC8800D80 driver.
# Tested on Ubuntu 24.04. Needs: git make gcc gcc-arm-linux-gnueabihf bc bison flex libssl-dev, and about 3 GB.
set -e
SRC="$(cd "$(dirname "$0")" && pwd)"; OUT="$SRC/../stick/pandory_config/wifi"; [ -n "$2" ] && OUT="$(cd "$2" && pwd)"
W="${1:-/tmp/pandory-wifi-build}"; mkdir -p "$W/tc"; W="$(cd "$W" && pwd)"
KERNEL=8f3cd5ef835c52e645b83a906b4d9d0fa265a814      # rockchip-linux 4.4.159
DRIVER=c04c75da962712c2d88474d641cb6c9b0ae5ef6b
[ -d "$W/k" ] || { git clone --filter=blob:none --no-checkout --single-branch -b develop-4.4 --shallow-since=2018-09-20 https://github.com/rockchip-linux/kernel "$W/k"; git -C "$W/k" checkout -q "$KERNEL"; }
[ -d "$W/aic" ] || { git clone https://github.com/saarp/CM762_Driver "$W/aic"; git -C "$W/aic" checkout -q "$DRIVER"; }
for T in ld as ar nm objcopy objdump strip readelf size; do ln -sf "$(command -v arm-linux-gnueabihf-$T)" "$W/tc/box-$T"; done
printf '#!/bin/sh\nexec arm-linux-gnueabihf-gcc -mfloat-abi=soft "$@"\n' > "$W/tc/box-gcc"; chmod +x "$W/tc/box-gcc"
export ARCH=arm CROSS_COMPILE="$W/tc/box-"
km() { make -C "$W/k" HOSTCFLAGS="-O2 -fcommon -w" KCFLAGS="-w -fno-pic -Werror=implicit-function-declaration" -j"$(nproc)" "$@"; }
cp "$SRC/kernel-4.4.159-dx3a.config" "$W/k/.config"
(cd "$W/k" && scripts/config -e WIRELESS -m CFG80211 -d CFG80211_WEXT -d CFG80211_DEFAULT_PS -d RFKILL -d CFG80211_DEBUGFS -d CFG80211_INTERNAL_REGDB -d MAC80211 -d WLAN -d LOCALVERSION_AUTO)
km olddefconfig; km modules_prepare; km M=net/wireless modules
D="$W/aic/Linux/aic8800_linux_driver/drivers/aic8800"
km M="$D" CONFIG_PLATFORM_UBUNTU=n KCPPFLAGS="-include $SRC/compat-4.4.h" KBUILD_EXTRA_SYMBOLS="$W/k/net/wireless/Module.symvers" modules
for M in "$W/k/net/wireless/cfg80211.ko" "$D/aic_load_fw/aic_load_fw.ko" "$D/aic8800_fdrv/aic8800_fdrv.ko"; do arm-linux-gnueabihf-strip --strip-debug -o "$OUT/${M##*/}" "$M"; echo "built ${M##*/}"; done
