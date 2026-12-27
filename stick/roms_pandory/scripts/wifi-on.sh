#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Turns wifi on and starts the page for copying games. Run it from the game menu.
# Settings: pandory_config/wifi.txt    Result: pandory_config/wifi-log.txt (last run) and wifi-history.txt (all runs)
USB="${USB_DIR:-/media/usb0}"; SYS="${SYS_DIR:-/sys}"; PC="$USB/pandory_config"; T="$PC/wifi"; L="$PC/wifi-log.txt"; H="$PC/wifi-history.txt"; C="$PC/wifi.txt"; R="${RUN_DIR:-/tmp}/boxwifi"
Z="${NAP:-1}"      # length of a "second", for tests
say() { echo "[$(cut -d. -f1 /proc/uptime)s] $*" >> "$L"; sync; }
# AUTO=1: started by the box itself, so nothing on the screen
[ -n "$AUTO" ] && HOLD=0
show() { [ -n "$AUTO" ] || "$T/boxshow" "$@" >> "$L" 2>&1; }      # on the cabinet's screen
fail() { say "FAILED: $*"; show "Wifi did not start" "" "$*"; sleep "${HOLD:-12}"; exit 1; }
nap() { N2=0; while [ "$N2" -lt "$1" ]; do sleep "$Z"; N2=$((N2+1)); done; }
address() { ifconfig "$IF" 2> /dev/null | sed -n 's/.*inet addr:\([0-9.]*\).*/\1/p'; }
running() { pidof "$1" > /dev/null 2>&1; }
ids() { for D in "$SYS"/bus/usb/devices/*; do [ -f "$D/idVendor" ] && echo "$(cat "$D/idVendor"):$(cat "$D/idProduct") $D"; done; }
# sticks with the AIC8800D80 chip: first a small disk (a69c:57xx), then waiting for its program (a69c:8d80), then ready
READY='^(368b:8d8[3458]|a69c:8d8[13]|2357:014[bef]|2604:001f) '
aic() { ids | grep -E "^a69c:(57..|8d80) |$READY" | head -n 1; }
# UNTESTED: sticks with other chips. other/sticks.txt says which driver belongs to which USB number
driver() { tr -d '\r' < "$T/other/sticks.txt" 2> /dev/null | sed -n "s/^$1 //p" | head -n 1; }
other() { ids | while read -r A B; do [ -n "$(driver "$A")" ] && { echo "$A $B"; break; }; done; }
stick() { S1=$(aic); [ -n "$S1" ] || S1=$(other); [ -n "$S1" ] && echo "$S1"; }
parts() {    # the files a driver needs, in the right order
    case "$1" in
        mt7601u) echo "mac80211 mt7601u";;
        rt2800usb) echo "mac80211 rt2x00lib rt2x00usb rt2800lib rt2800usb";;
        rtl8192cu) echo "mac80211 rtlwifi rtl_usb rtl8192c-common rtl8192cu";;
        8812au|8821au|8821cu|88x2bu|8188eu) echo "$1";;      # Realtek's own drivers, complete in one file
    esac
}
LOADED="8812au 8821au 8821cu 88x2bu 8188eu rtl8192cu rtl8192c_common rtl_usb rtlwifi rt2800usb rt2800lib rt2x00usb rt2x00lib mt7601u mac80211 aic8800_fdrv aic_load_fw"      # to unload, last one first
dev() { for D in "$SYS"/class/net/*; do [ -e "$D/phy80211" ] && echo "${D##*/}"; done | head -n 1; }
get() { tr -d '\r' < "$C" | sed -n "s/^$1=//p" | head -n 1; }
kern() { { echo "--- kernel"; dmesg | grep -v "key: " | tail -n "$1"; echo "---"; } >> "$L"; }
limit() {   # limit SECONDS COMMAND...: a stuck driver must not hold up the script for ever
    M=$1; shift; "$@" >> "$L" 2>&1 & K=$!; N3=0
    while kill -0 "$K" 2> /dev/null; do N3=$((N3+1)); [ "$N3" -gt "$M" ] && { say "no answer from: $*"; return 1; }; sleep "$Z"; done; wait "$K"
}
load() {    # with a time limit: a driver that hangs must not stop everything
    say "loading ${1##*/}"; limit "${LOADMAX:-60}" "$T/boxtool" insmod "$@" || { WHY="${1##*/} did not load"; return 1; }; }

no_disk() {     # some sticks first show themselves as a small disk with Windows drivers: eject it
    nap 3; P=$(stick | cut -d' ' -f2)
    for B in "$P"/*/host*/target*/*/block/*; do
        [ -e "$B" ] || continue
        DEV="/dev/${B##*/}"; for M in $(grep "^$DEV" /proc/mounts | cut -d' ' -f2); do umount "$M"; done
        "$T/boxtool" eject "$DEV" >> "$L" 2>&1
    done
}

device() {      # find the stick, switch it to wifi mode, load the driver
    IF=$(dev); [ -n "$IF" ] && return 0
    N=0; while [ -z "$(stick)" ]; do N=$((N+1)); [ "$N" -ge "${WAIT:-40}" ] && { WHY="wifi stick not found"; return 1; }; nap 1; done
    [ -n "$(aic)" ] || { device_other; return; }
    [ -s "$T/fw/fmacfw_8800d80_u02.bin" ] || fail "the firmware files are missing, see the README"
    if stick | grep -q '^a69c:57'; then      # the stick first shows itself as a small disk with Windows drivers
        no_disk
        N=0; while [ -z "$(stick)" ] || stick | grep -q '^a69c:57'; do N=$((N+1)); [ "$N" -ge 15 ] && { WHY="the wifi stick did not switch to wifi mode"; return 1; }; nap 1; done
    fi
    say "stick: $(stick), driver: $([ "$K1" = "$T" ] && echo first || echo improved)"
    load "$T/cfg80211.ko" || return 1
    cat "$K1"/aic*.ko "$T"/fw/* > /dev/null 2>&1; sync      # read everything first: less traffic on the USB while the stick gets its program
    load "$K1/aic_load_fw.ko" "aic_fw_path=$T/fw" || return 1
    # after getting its program the stick comes back with its own number
    N=0; while ! stick | grep -qE "$READY"; do N=$((N+1)); [ "$N" -ge 15 ] && { WHY="the wifi stick did not accept its program"; return 1; }; nap 1; done
    nap 1; load "$K1/aic8800_fdrv.ko" ps_on=0 || return 1
    N=0; while IF=$(dev); [ -z "$IF" ]; do N=$((N+1)); [ "$N" -ge 20 ] && { WHY="no wifi device appeared"; return 1; }; nap 1; done
}

device_other() {        # UNTESTED: sticks with another chip than the AIC8800D80
    S=$(stick); W=$(driver "${S%% *}")
    if [ "$W" = disk ]; then
        no_disk
        N=0; while S=$(stick); W=$(driver "${S%% *}"); [ -z "$W" ] || [ "$W" = disk ]; do N=$((N+1)); [ "$N" -ge 15 ] && { WHY="the wifi stick did not switch to wifi mode, or has an unknown chip"; return 1; }; nap 1; done
    fi
    say "stick: $S, driver $W (not tested)"
    [ -n "$(parts "$W")" ] || { WHY="no driver for this wifi stick"; return 1; }
    # where the kernel looks for firmware. printf: a line end would become part of the name
    printf '%s' "$T/other/fw" > "$SYS/module/firmware_class/parameters/path" || { WHY="could not set the firmware folder"; return 1; }
    load "$T/cfg80211.ko" || return 1
    OPT=; case "$W" in 8*) OPT="rtw_power_mgnt=0 rtw_ips_mode=0";; esac      # no power saving
    for M1 in $(parts "$W"); do load "$T/other/$M1.ko" $OPT || return 1; done
    N=0; while IF=$(dev); [ -z "$IF" ]; do N=$((N+1)); [ "$N" -ge 20 ] && { WHY="no wifi device appeared"; return 1; }; nap 1; done
}

join() {        # log in to the network and get an address
    for P in udhcpc wpa_supplicant; do killall "$P" 2> /dev/null; done
    nap 1; : > "$R-wpa.log"
    limit 12 ifconfig "$IF" down || { WHY="the wifi stick does not answer"; return 1; }
    limit 12 ifconfig "$IF" up || { WHY="the wifi stick does not answer"; return 1; }
    "$T/wpa_supplicant" -B -D nl80211 -i "$IF" -c "$R-wpa.conf" -f "$R-wpa.log" >> "$L" 2>&1 || { WHY="the wifi login program did not start"; return 1; }
    N=0; until grep -q "CTRL-EVENT-CONNECTED" "$R-wpa.log"; do
        N=$((N+1)); S=$(tail -n 6 "$R-wpa.log" | grep -c "SCAN-FAILED")
        [ "$N" -gt 10 ] && [ "$S" -ge 6 ] && { WHY="the wifi stick is stuck"; return 1; }
        [ -z "$(dev)" ] && { WHY="the wifi stick disappeared (too little power?)"; return 1; }
        if [ "$N" -ge "${JOIN:-40}" ]; then
            WHY="could not log in to the network"
            grep -q "Trying to associate" "$R-wpa.log" || WHY="network not found, check name= in wifi.txt (capitals matter)"
            grep -q "pre-shared key may be incorrect\|WRONG_KEY" "$R-wpa.log" && WHY="login refused: wrong wifi password, or a weak signal"
            return 1
        fi; nap 1
    done
    say "logged in to the network"
    udhcpc -i "$IF" -s "$T/udhcpc.sh" -x hostname:pandora -t 8 -T 3 -A 5 -b -S >> "$L" 2>&1
    N=0; while IP=$(address); [ -z "$IP" ]; do N=$((N+1)); [ "$N" -ge 25 ] && { WHY="the router gave no address"; return 1; }; nap 1; done
}

restart_stick() {   # unload the driver and let the stick start again
    say "restarting the wifi stick"
    for P in udhcpc wpa_supplicant; do killall "$P" 2> /dev/null; done; nap 1
    for M1 in $LOADED; do grep -q "^$M1 " "${MODULES:-/proc/modules}" && { limit 25 rmmod "$M1" || { WHY="the driver is stuck: switch the power off for 10 seconds"; return 1; }; }; done
    X=$(stick); [ -n "$X" ] || return 0
    P=${X#* }; WAS=$(cat "$P/devnum")
    # this stick starts again by itself when its USB port goes to sleep
    { echo 0 > "$P/power/autosuspend_delay_ms"; echo auto > "$P/power/control"; } 2> /dev/null
    N=0; while [ -e "$P/devnum" ] && [ "$(cat "$P/devnum" 2> /dev/null)" = "$WAS" ]; do N=$((N+1)); [ "$N" -ge 6 ] && break; nap 1; done
    if [ "$(cat "$P/devnum" 2> /dev/null)" = "$WAS" ]; then
        echo on > "$P/power/control" 2> /dev/null
        limit 10 "$T/boxtool" usbreset "$(printf '/dev/bus/usb/%03d/%03d' "$(cat "$P/busnum")" "$WAS")"
    fi
    nap 3; say "stick now: $(stick)"; return 0
}

umask 077
# one at a time: wait while another wifi-on is still busy
N=0; while [ -s "$R.pid" ] && kill -0 "$(cat "$R.pid")" 2> /dev/null; do [ "$N" = 0 ] && show "Wifi is already starting..." "" "One moment"; N=$((N+1)); [ "$N" -ge 240 ] && exit 1; sleep "$Z"; done
echo $$ > "$R.pid"
# the box restarts itself when a program hangs for 2 minutes, also when only the wifi driver hangs. Write it down instead
KN="${KNOBS:-/proc/sys/kernel}"; { echo 0 > "$KN/hung_task_panic"; echo 45 > "$KN/hung_task_timeout_secs"; } 2> /dev/null
# keep what is known about a crash: the log of a run that never finished, and the last words of the kernel
# the improved driver, or the first one when that went wrong
K1="$T/new"; [ -s "$K1/aic8800_fdrv.ko" ] && [ -s "$K1/aic_load_fw.ko" ] || K1="$T"
[ -e "$PC/wifi-busy" ] && { K1="$T"; cat "$L"; echo "========== this run was cut off"; } >> "$H" 2> /dev/null
if [ ! -e "$R-crash" ]; then : > "$R-crash"
    for F in "${PST:-/sys/fs/pstore}"/*; do [ -s "$F" ] && { echo "--- ${F##*/}"; tail -n 250 "$F" | grep -av "key: "; }; done > "$R-crash.txt" 2> /dev/null
    [ -s "$R-crash.txt" ] && cat "$R-crash.txt" > "$PC/last-crash.txt"; rm -f "$R-crash.txt"
fi
: > "$PC/wifi-busy"; sync
[ "$(cat "$H" 2> /dev/null | wc -c)" -gt 400000 ] && { tail -c 200000 "$H" > "$H.new"; mv -f "$H.new" "$H"; }
trap 'cat "$L" >> "$H"; echo "==========" >> "$H"; rm -f "$PC/wifi-busy"; sync; rm -f "$R.pid"' EXIT
: > "$L"; exec 2>> "$L"; say "started ${AUTO:+by the box}"

show "Starting wifi..." "" "This takes about a minute"
[ -s "$C" ] || fail "pandory_config/wifi.txt is missing"
NAME=$(get name); PASS=$(get password); WEB=$(get web_password); CC=$(get country)
[ -n "$NAME" ] || fail "fill in name= in wifi.txt"
[ "${#WEB}" -ge 4 ] || fail "fill in web_password= in wifi.txt, at least 4 characters"
[ -z "$PASS" ] || [ "${#PASS}" -ge 8 ] || fail "the wifi password in wifi.txt is too short (at least 8 characters)"
echo "$CC" | grep -qE '^[A-Z][A-Z]$' || CC=
HEX=$(printf '%s' "$NAME" | hexdump -v -e '1/1 "%02x"')
{
    [ -n "$CC" ] && echo "country=$CC"; echo "network={"; echo "  ssid=$HEX"; echo "  scan_ssid=1"
    if [ -n "$PASS" ]; then echo "  key_mgmt=WPA-PSK WPA-PSK-SHA256"; echo "  ieee80211w=1"; echo "  psk=\"$PASS\""; else echo "  key_mgmt=NONE"; fi
    echo "}"
} > "$R-wpa.conf" || fail "could not write in /tmp"

# already connected? then only start what is missing and show the address again
IF=$(dev); IP=
[ -z "$FRESH" ] && [ -n "$IF" ] && [ "$(cat "$SYS/class/net/$IF/carrier" 2> /dev/null)" = 1 ] && running wpa_supplicant && IP=$(address)
if [ -n "$IP" ]; then say "already connected"; else
    TRY=1; [ -n "$FRESH" ] && restart_stick
    until device && join; do
        say "attempt $TRY: $WHY"; tail -n 25 "$R-wpa.log" >> "$L" 2> /dev/null; kern 60
        [ "$TRY" -ge 3 ] && fail "$WHY"
        TRY=$((TRY+1)); [ "$TRY" = 3 ] && K1="$T"; show "Starting wifi..." "" "$WHY" "Trying again ($TRY of 3)"
        restart_stick || fail "$WHY"
    done
fi

printf '%s\n' "$WEB" > "$R-web"
running boxweb || "$T/boxweb" "$USB" 80 "$R-web" >> "$L" 2>&1 || fail "the page did not start"
# ssh, only for the keys in ssh-keys.txt (no passwords). The page works without it.
if [ -s "$T/ssh-keys.txt" ]; then
    [ -s "$T/ssh-host-key" ] || "$T/dropbearkey" -t ed25519 -f "$T/ssh-host-key" > /dev/null
    if running dropbear || BOX_KEYS="$T/ssh-keys.txt" "$T/dropbear" -r "$T/ssh-host-key" -P "$R-ssh.pid" -p 22 -j -k; then SSH="ssh root@$IP"; say "ssh is on: $SSH"; else say "ssh did not start"; fi
fi
say "SUCCESS: http://$IP (user name: box, password: your web_password)"
echo "http://$IP" > "$PC/wifi-address.txt"; sync
# keeps an eye on the connection and repairs it
if [ -z "$WATCHER" ] && ! { [ -s "$R-watch.pid" ] && kill -0 "$(cat "$R-watch.pid")" 2> /dev/null; }; then setsid sh "$T/wifi-watch.sh" < /dev/null > /dev/null 2>&1 & fi
show "Wifi is on" "" "Page: http://$IP" "User name: box" "" "$SSH"
sleep "${HOLD:-10}"
