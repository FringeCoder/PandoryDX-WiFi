#!/bin/sh
# called by udhcpc when the router gives an address
case "$1" in
    deconfig) ifconfig "$interface" 0.0.0.0 ;;
    bound|renew)
        ifconfig "$interface" "$ip" ${subnet:+netmask $subnet} ${broadcast:+broadcast $broadcast}
        while route del default gw 0.0.0.0 dev "$interface" 2> /dev/null; do :; done
        for R in $router; do route add default gw "$R" dev "$interface"; break; done ;;
esac
