#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Builds the kernel modules for the box: cfg80211 (from the kernel), the AIC8800D80 driver, and the untested drivers in other/.
# Tested on Ubuntu 24.04. Needs: git make gcc gcc-arm-linux-gnueabihf bc bison flex libssl-dev kmod, and about 3 GB.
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

# UNTESTED drivers for other chips, from the same kernel. Nothing may be switched on that changes the kernel itself (WIRELESS_EXT, LEDS_TRIGGERS).
(cd "$W/k" && scripts/config -e WLAN -m MAC80211 -d MAC80211_LEDS -d MAC80211_DEBUGFS -d MAC80211_MESH -m RT2X00 -m RT2800USB -e RT2800USB_RT33XX -e RT2800USB_RT35XX \
    -e RT2800USB_RT53XX -e RT2800USB_RT55XX -e WL_MEDIATEK -m MT7601U -m RTL_CARDS -m RTL8192CU -d RTLWIFI_DEBUG -d RTL8XXXU -d ATH_CARDS -d R8188EU)
km olddefconfig; km modules_prepare
! grep -E '^CONFIG_(WIRELESS_EXT|LEDS_TRIGGERS)=' "$W/k/.config" || { echo "wrong kernel settings"; exit 1; }
for M in net/wireless net/mac80211 drivers/net/wireless; do km M=$M modules; done
N="$W/k/drivers/net/wireless"; R="$N/realtek/rtlwifi"; mkdir -p "$OUT/other"
for M in "$W/k/net/mac80211/mac80211.ko" "$N/mediatek/mt7601u/mt7601u.ko" "$N"/rt2x00/rt2x00lib.ko "$N"/rt2x00/rt2x00usb.ko "$N"/rt2x00/rt2800lib.ko "$N"/rt2x00/rt2800usb.ko \
    "$R/rtlwifi.ko" "$R/rtl_usb.ko" "$R/rtl8192c/rtl8192c-common.ko" "$R/rtl8192cu/rtl8192cu.ko"; do arm-linux-gnueabihf-strip --strip-debug -o "$OUT/other/${M##*/}" "$M"; echo "built other/${M##*/}"; done
# which USB number needs which driver
for M in mt7601u rt2800usb rtl8192cu; do modinfo -F alias "$OUT/other/$M.ko" | sed -n "s/^usb:v\(....\)p\(....\).*/\1:\2/p" | tr A-F a-f | sed "s/\$/ $M/"; done | sort -u > "$OUT/other/sticks.txt"
