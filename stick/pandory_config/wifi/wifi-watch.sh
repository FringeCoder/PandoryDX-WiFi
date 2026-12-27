#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Started by wifi-on. Looks every 10 seconds if wifi still works, writes down what happened and repairs it.
USB="${USB_DIR:-/media/usb0}"; SYS="${SYS_DIR:-/sys}"; PC="$USB/pandory_config"; H="$PC/wifi-history.txt"; R="${RUN_DIR:-/tmp}/boxwifi"
echo $$ > "$R-watch.pid"
say() { echo "[$(cut -d. -f1 /proc/uptime)s] watch: $*" >> "$H"; sync; }
state() {
    IF=; for D in "$SYS"/class/net/*; do [ -e "$D/phy80211" ] && IF=${D##*/}; done
    [ -n "$IF" ] || { echo "the wifi stick disappeared"; return; }
    pidof wpa_supplicant > /dev/null 2>&1 || { echo "the login program stopped"; return; }
    [ "$(cat "$SYS/class/net/$IF/carrier" 2> /dev/null)" = 1 ] || { echo "not connected to the network"; return; }
    ifconfig "$IF" | grep -q "inet addr" || { echo "no address"; return; }
    GW=$(route -n | grep "^0.0.0.0 .* $IF\$" | head -n 1 | tr -s ' ' | cut -d' ' -f2)
    [ -n "$GW" ] || { echo ok; return; }
    if ping -c 1 -W 3 "$GW" > /dev/null 2>&1 || ping -c 3 -W 4 "$GW" > /dev/null 2>&1; then : > "$R-gw"; echo ok; elif [ -e "$R-gw" ]; then echo "the router does not answer"; else echo ok; fi
}
protect() {     # if a game fills the memory or keeps the box busy, wifi must go on
    for P in wpa_supplicant udhcpc boxweb dropbear; do for I in $(pidof "$P" 2> /dev/null); do { echo -600 > "/proc/$I/oom_score_adj"; renice -n -5 -p "$I"; } > /dev/null 2>&1; done; done
    { echo -600 > "/proc/$$/oom_score_adj"; } 2> /dev/null
}
protect; BAD=0; FIXES=0; GOOD=0; say "on"
while :; do
    sleep "${STEP:-10}"; [ -d "$PC" ] || continue
    S=$(state)
    if [ "$S" = ok ]; then
        [ "$BAD" -gt 0 ] && say "works again"
        BAD=0; GOOD=$((GOOD+1)); [ "$GOOD" -ge 60 ] && FIXES=0
        continue
    fi
    GOOD=0; BAD=$((BAD+1))
    if [ "$BAD" = 1 ]; then
        N=40; [ "$S" = "the router does not answer" ] && N=5
        say "PROBLEM: $S"; { cat /proc/loadavg; grep MemAvailable /proc/meminfo; for D in "$SYS"/bus/usb/devices/*; do [ -f "$D/idVendor" ] && echo "usb $(cat "$D/idVendor"):$(cat "$D/idProduct") ${D##*/}"; done; tail -n 15 "$R-wpa.log"; dmesg | grep -v "key: " | tail -n "$N"; dmesg | grep -aE "aic8800: |Unable to handle|BUG|PC is at|LR is at|end trace|\] \[<" | tail -n 40; } >> "$H" 2>&1; sync
    fi
    # no answer from the router while the rest is fine: often just a busy box. Wait about 3 minutes before starting wifi again
    M=3; [ "$S" = "the router does not answer" ] && M=9
    [ "$BAD" -lt "$M" ] && continue
    FIXES=$((FIXES+1)); [ "$FIXES" -gt 4 ] && { [ $((BAD % 30)) = 0 ] || continue; }
    say "repair $FIXES"; WATCHER=1 AUTO=1 FRESH=1 WAIT=10 sh "$USB/roms_pandory/scripts/wifi-on.sh"
    protect; BAD=0
done
