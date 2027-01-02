#!/bin/bash
# The service with the real systemd-networkd, nftables and WireGuard: this computer, and
# another beside it that gives out addresses and has the other end of a private network.
# Each is a network namespace, which takes CAP_NET_ADMIN and CAP_SYS_ADMIN: it is run in a
# container of its own (scripts/test-compositor.sh).
#
#   network.sh <jinx-network> <base/recipes>
set -euo pipefail
program="$(realpath "$1")" recipes="$(realpath "$2")"
work="$(mktemp -d)"
log="$work/log"

finish() {
    local status=$?
    trap - EXIT
    [ "$status" = 0 ] || { echo "-- what it says"; "$program" list; echo "-- the log"; tail -n 60 "$log" || true; }
    # shellcheck disable=SC2046
    kill $(jobs -p) 2> /dev/null || true
    # While one lives, its namespace is in use.
    wait 2> /dev/null || true
    ip netns del me 2> /dev/null || true
    ip netns del other 2> /dev/null || true
    rm -rf "$work"
    exit "$status"
}
trap finish EXIT
export LC_ALL=C.UTF-8

fail() { echo "network: $*" >&2; exit 1; }
me() { ip netns exec me "$@"; }
other() { ip netns exec other "$@"; }
until_() {
    local what="$1" deadline=$((SECONDS + 20))
    shift
    until "$@" > /dev/null 2>&1; do
        [ "$SECONDS" -lt "$deadline" ] || fail "waited in vain: $what"
        sleep 0.1
    done
}
# What is given is a pattern.
# shellcheck disable=SC2053
says() { local said; said="$("$program" list 2>&1)" || true; [[ "$said" == $1 ]]; }
# What the other one answers at a port, or "refused".
ask() { { ip netns exec "$1" timeout 2 ncat --recv-only "$2" "$3" 2> /dev/null || true; } | { read -r line || line=refused; echo "$line"; }; }

ip netns add me
ip netns add other
ip link add name net0 netns me type veth peer name net0 netns other
ip -n me link set lo up
ip -n other link set lo up
ip -n other address add 10.9.0.1/24 dev net0
ip -n other link set net0 up
# Somewhere beyond it, which only the private network leads to.
ip -n other address add 10.50.0.1/32 dev lo

me ncat -lk 8000 -c 'echo this one' &
other ncat -lk 8000 -c 'echo the other' &

echo "-- a cable works with nothing to set up"
mkdir -p /run/dbus /run/systemd/netif /run/systemd/network /usr/lib/systemd/network /var/lib/jinx-network
rm -rf /run/dbus/system_bus_socket /run/systemd/network/* /var/lib/jinx-network/*
chown -R systemd-network /run/systemd/netif
# A pair such as this is of a kind, as no cable is.
sed 's/^Kind=.*/Name=net0/' "$recipes/jinx-network/80-jinx-wired.network" > /usr/lib/systemd/network/80-jinx-wired.network
install -m 644 "$recipes/jinx-network/io.jinx.Network.conf" /usr/share/dbus-1/system.d/
install -D -m 644 -t /usr/share/polkit-1/actions "$recipes/jinx-network/io.jinx.Network.policy"
dbus-daemon --system --nofork --nopidfile >> "$log" 2>&1 &
until_ "the bus" test -S /run/dbus/system_bus_socket
/usr/lib/polkit-1/polkitd --no-debug >> "$log" 2>&1 &
other dnsmasq --keep-in-foreground --conf-file=/dev/null --port=0 --interface=net0 --bind-interfaces --no-ping \
    --dhcp-range=10.9.0.50,10.9.0.60,1h --dhcp-option=option:router,10.9.0.1 --dhcp-option=option:dns-server,10.9.0.1 \
    --dhcp-option=114,https://log.in/here --dhcp-leasefile="$work/leases" --pid-file="$work/dnsmasq" >> "$log" 2>&1 &
"$program" prepare
# No udev is here to say that a device is ready, which networkd takes from a read-only /sys.
# shellcheck disable=SC2016
me sh -c 'mount -o remount,ro /sys && exec "$@"' sh \
    setpriv --reuid=systemd-network --regid=systemd-network --init-groups \
    --inh-caps=+net_admin,+net_raw,+net_bind_service --ambient-caps=+net_admin,+net_raw,+net_bind_service \
    /usr/lib/systemd/systemd-networkd >> "$log" 2>&1 &
# As its unit waits for it.
until_ "networkd" busctl --system status org.freedesktop.network1
me setpriv --regid=systemd-network --clear-groups --bounding-set=-all,+net_admin --inh-caps=-all \
    "$program" >> "$log" 2>&1 &
until_ "an address" says $'net0\twired\tonline\t10.9.0.5*/24\t10.9.0.1\t10.9.0.1\thttps://log.in/here*'
[ "$(ask me 10.9.0.1 8000)" = 'the other' ] || fail "the other is not reached"
address="$(ip -n me -4 -brief address show dev net0 | awk '{ sub("/.*", "", $3); print $3 }')"

echo "-- the firewall keeps others out, and nobody in"
[ "$(ask other "$address" 8000)" = 'this one' ] || fail "nothing is reached without a firewall, so the rest would prove nothing"
me nft -f "$recipes/nftables/firewall.nft"
me nft -f "$recipes/nftables/firewall.nft"
[ "$(ask other "$address" 8000)" = refused ] || fail "the firewall lets others in"
[ "$(ask me 10.9.0.1 8000)" = 'the other' ] || fail "the firewall keeps this one in"
[ "$(ask me 127.0.0.1 8000)" = 'this one' ] || fail "the firewall keeps this one from itself"
other ping -c 1 -W 2 "$address" > /dev/null || fail "no ping is answered"
# And an address is still given anew.
ip -n me link set net0 down
until_ "no address" says $'net0\twired\toff\t*'
ip -n me link set net0 up
until_ "an address behind the firewall" says $'net0\twired\tonline\t*'

echo "-- who is asked for names"
"$program" dns 9.9.9.9 2620:fe::fe --private
until_ "the servers" says $'net0\twired\tonline\t*\t10.9.0.1\t9.9.9.9 2620:fe::fe\t*'
"$program" dns
until_ "the network's server" says $'net0\twired\tonline\t*\t10.9.0.1\t10.9.0.1\t*'

echo "-- a private network"
for name in mine theirs; do (umask 077; wg genkey > "$work/$name"; wg pubkey < "$work/$name" > "$work/$name.pub"); done
ip -n other link add wg0 type wireguard
other wg set wg0 private-key "$work/theirs" listen-port 51820 peer "$(cat "$work/mine.pub")" allowed-ips 10.8.0.2/32
ip -n other address add 10.8.0.1/24 dev wg0
ip -n other link set wg0 up
configuration() {
    printf '[Interface]\nPrivateKey = %s\nAddress = 10.8.0.2/24\nDNS = 10.8.0.1\n[Peer]\nPublicKey = %s\nEndpoint = 10.9.0.1:51820\nAllowedIPs = %s\n' \
        "$(cat "$work/mine")" "$(cat "$work/theirs.pub")" "$1"
}
part="$(configuration 10.8.0.0/24 | "$program" vpn add Office)"
all="$(configuration '0.0.0.0/0, ::/0' | "$program" vpn add Everything)"
if { configuration 10.8.0.0/24; echo '[Interface]'; echo 'PostUp = touch /tmp/harmed'; } | "$program" vpn add Bad 2> "$work/why"; then fail "a command in a private network is taken"; fi
grep -q 'run a command' "$work/why" || fail "it is refused for another reason: $(cat "$work/why")"
[[ "$("$program" vpn)" == "$part"$'\toff\tOffice\t10.9.0.1:51820\n'"$all"$'\toff\tEverything\t10.9.0.1:51820' ]] || fail "they are not kept: $("$program" vpn)"

"$program" vpn on "$part"
until_ "the private network" says "*jinx-vpn$part"$'\tvpn\tonline\t10.8.0.2/24\t*'
[ "$(ask me 10.8.0.1 8000)" = 'the other' ] || fail "nobody is at the other end"
[ "$(stat -c '%a %G' "/run/systemd/network/50-jinx-vpn$part.netdev")" = '640 systemd-network' ] || fail "its keys are for others to read"
[[ "$(ip -n me route get 10.50.0.1)" == *'dev net0'* ]] || fail "what is not its own goes through it"
[ "$(ask me 10.9.0.1 8000)" = 'the other' ] || fail "the network next door is gone"

echo "-- all through a private network, which takes the other's place"
"$program" vpn on "$all"
until_ "the other private network" says "*jinx-vpn$all"$'\tvpn\tonline\t*'
says "*jinx-vpn$part*" && fail "two are on at once"
until_ "the way through it" bash -c '[[ "$(ip -n me route get 1.2.3.4)" == *"dev jinx-vpn"* ]]'
[ "$(ask me 10.50.0.1 8000)" = 'the other' ] || fail "what is beyond it is not reached"
[[ "$(ip -n me route get 10.9.0.1)" == *'dev net0'* ]] || fail "the network next door goes through it"
"$program" vpn off "$all"
until_ "no private network" bash -c '! ip -n me link show "jinx-vpn'"$all"'" > /dev/null 2>&1'
until_ "the way out as before" bash -c '[[ "$(ip -n me route get 1.2.3.4)" == *"dev net0"* ]]'
[ -z "$(ip -n me rule show | grep 51820 || true)" ] || fail "its rules are left behind"
"$program" vpn remove "$part"
"$program" vpn remove "$all"
[ -z "$("$program" vpn)" ] || fail "they are still kept"

echo "the network: ok"
