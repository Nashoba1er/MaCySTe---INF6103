#!/bin/sh
iptables -N NMEA_FILTER 2>/dev/null || true
iptables -F NMEA_FILTER
for ip in $NMEA_ALLOWED_IPS
do
    iptables -A NMEA_FILTER -s "$ip" -j ACCEPT
done
iptables -A NMEA_FILTER -j DROP
iptables -C INPUT -d "$NMEA_HOST" -p udp --dport "$NMEA_PORT" -j NMEA_FILTER 2>/dev/null || \
iptables -I INPUT 1 -d "$NMEA_HOST" -p udp --dport "$NMEA_PORT" -j NMEA_FILTER

iptables -N ASTERIX_FILTER 2>/dev/null || true
iptables -F ASTERIX_FILTER
for ip in $ASTERIX_ALLOWED_IPS
do
    iptables -A ASTERIX_FILTER -s "$ip" -j ACCEPT
done
iptables -A ASTERIX_FILTER -j DROP
iptables -C INPUT -d "$ASTERIX_HOST" -p udp --dport "$ASTERIX_PORT" -j ASTERIX_FILTER 2>/dev/null || \
iptables -I INPUT 1 -d "$ASTERIX_HOST" -p udp --dport "$ASTERIX_PORT" -j ASTERIX_FILTER

exec /usr/bin/supervisord -c /etc/supervisord.conf