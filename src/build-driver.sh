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
# the maker's driver, and the improved one in new/ with aic8800-box.patch (see the README). wifi-on falls back to the first
aic() {     # aic SOURCE OUTPUT
    D="$1/Linux/aic8800_linux_driver/drivers/aic8800"; mkdir -p "$2"
    km M="$D" CONFIG_PLATFORM_UBUNTU=n KCPPFLAGS="-include $SRC/compat-4.4.h" KBUILD_EXTRA_SYMBOLS="$W/k/net/wireless/Module.symvers" modules
    for M in "$D/aic_load_fw/aic_load_fw.ko" "$D/aic8800_fdrv/aic8800_fdrv.ko"; do arm-linux-gnueabihf-strip --strip-debug -o "$2/${M##*/}" "$M"; echo "built $2/${M##*/}"; done
}
arm-linux-gnueabihf-strip --strip-debug -o "$OUT/cfg80211.ko" "$W/k/net/wireless/cfg80211.ko"; echo "built cfg80211.ko"
[ -d "$W/aic-new" ] || { git clone "$W/aic" "$W/aic-new"; git -C "$W/aic-new" checkout -q "$DRIVER"; git -C "$W/aic-new" apply "$SRC/aic8800-box.patch"; }
aic "$W/aic" "$OUT"
aic "$W/aic-new" "$OUT/new"

# UNTESTED drivers for other chips, from the same kernel. Nothing may be switched on that changes the kernel itself (WIRELESS_EXT, LEDS_TRIGGERS).
(cd "$W/k" && scripts/config -e WLAN -m MAC80211 -d MAC80211_LEDS -d MAC80211_DEBUGFS -d MAC80211_MESH -m RT2X00 -m RT2800USB -e RT2800USB_RT33XX -e RT2800USB_RT35XX \
    -e RT2800USB_RT53XX -e RT2800USB_RT55XX -e WL_MEDIATEK -m MT7601U -m RTL_CARDS -m RTL8192CU -d RTLWIFI_DEBUG -d RTL8XXXU -d ATH_CARDS -d R8188EU)
km olddefconfig; km modules_prepare
! grep -E '^CONFIG_(WIRELESS_EXT|LEDS_TRIGGERS)=' "$W/k/.config" || { echo "wrong kernel settings"; exit 1; }
for M in net/wireless net/mac80211 drivers/net/wireless; do km M=$M modules; done
N="$W/k/drivers/net/wireless"; R="$N/realtek/rtlwifi"; mkdir -p "$OUT/other"
for M in "$W/k/net/mac80211/mac80211.ko" "$N/mediatek/mt7601u/mt7601u.ko" "$N"/rt2x00/rt2x00lib.ko "$N"/rt2x00/rt2x00usb.ko "$N"/rt2x00/rt2800lib.ko "$N"/rt2x00/rt2800usb.ko \
    "$R/rtlwifi.ko" "$R/rtl_usb.ko" "$R/rtl8192c/rtl8192c-common.ko" "$R/rtl8192cu/rtl8192cu.ko"; do arm-linux-gnueabihf-strip --strip-debug -o "$OUT/other/${M##*/}" "$M"; echo "built other/${M##*/}"; done
# UNTESTED: Realtek's own drivers, with their firmware inside
realtek() {     # realtek NAME CONFIG REPOSITORY COMMIT [make options]
    N1=$1; C1=$2; G="$W/realtek-$1"; U=$3; V=$4; shift 4
    [ -d "$G" ] || { git clone "https://github.com/$U" "$G"; git -C "$G" checkout -q "$V"; }
    # this one calls a function that kernel 4.4 doesn't have
    [ "$N1" != 8188eu ] || sed -i -e 's/cfg80211_connect_bss(wdev_to_ndev(pwdev), cur_network->network.MacAddress, bss/cfg80211_connect_result(wdev_to_ndev(pwdev), cur_network->network.MacAddress/' \
        -e 's/, GFP_ATOMIC, NL80211_TIMEOUT_UNSPECIFIED);/, GFP_ATOMIC);/' "$G/os_dep/linux/ioctl_cfg80211.c"
    make -C "$W/k" M="$G" HOSTCFLAGS="-O2 -fcommon -w" -j"$(nproc)" \
        KCFLAGS="-fno-pic -Wno-address-of-packed-member -Wno-missing-attributes -Wno-unused-result -Werror=incompatible-pointer-types -Werror=int-conversion -Werror=implicit-function-declaration -DCONFIG_LITTLE_ENDIAN -DCONFIG_IOCTL_CFG80211 -DRTW_USE_CFG80211_STA_EVENT" \
        CONFIG_PLATFORM_AUTODETECT=n CONFIG_PLATFORM_I386_PC=n CONFIG_RTW_DEBUG=n CONFIG_WIFI_MONITOR=n "$C1=m" KSRC="$W/k" KVER=4.4.159 TopDIR="$G" \
        KBUILD_EXTRA_SYMBOLS="$W/k/net/wireless/Module.symvers" "$@" modules
    arm-linux-gnueabihf-strip --strip-debug -o "$OUT/other/$N1.ko" "$G/$N1.ko"; echo "built other/$N1.ko"
}
realtek 8821au CONFIG_RTL8821AU morrownr/8821au-20210708 1a819991f5b75e64dfcf922b96a6681f367cbba0
realtek 8812au CONFIG_RTL8812AU morrownr/8812au-20210820 4722250273e4316daf9d8688e9916ea94c36a5ff
realtek 8821cu CONFIG_RTL8821CU morrownr/8821cu-20210916 bda65aac150d2cde0df9603206eec23a6f3b77c4
realtek 88x2bu CONFIG_RTL8822BU morrownr/88x2bu-20210702 418d71cc00cd18b4a671f8c49ecce9b19cbfd3c9
realtek 8188eu CONFIG_RTL8188EU aircrack-ng/rtl8188eus af3bf004458f76b7aec33e9ba552cd382ed1f5c3 CONFIG_MP_INCLUDED=n
# which USB number needs which driver. 0bda:1a2b is a Realtek stick that still shows itself as a disk
{ echo "0bda:1a2b disk"; for M in mt7601u rt2800usb rtl8192cu 8821au 8812au 8821cu 88x2bu 8188eu; do modinfo -F alias "$OUT/other/$M.ko" | sed -n "s/^usb:v\(....\)p\(....\).*/\1:\2/p" | tr A-F a-f | sed "s/\$/ $M/"; done; } | sort -u > "$OUT/other/sticks.txt"
