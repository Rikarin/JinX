#!/bin/bash
# The service with the real Avahi, nss-mdns and nftables: this computer and another one,
# which find each other over a cable with nothing else at it. Each is a network namespace,
# and the other has its own /run and name besides. That takes CAP_NET_ADMIN and
# CAP_SYS_ADMIN: it is run in a container of its own (scripts/test-compositor.sh).
#
#   nearby.sh <jinx-nearby> <base/recipes>
set -euo pipefail
program="$(realpath "$1")" recipes="$(realpath "$2")"
work="$(mktemp -d)"
log="$work/log"

finish() {
    local status=$?
    trap - EXIT
    [ "$status" = 0 ] || { echo "-- what it says"; "$program" name; cat "$work"/said-* 2> /dev/null || true; echo "-- the log"; grep -v "interface\|Registering\|Success\|Found user" "$log" | tail -n 30 || true; }
    # shellcheck disable=SC2046
    kill $(jobs -p) 2> /dev/null || true
    kill "$(cat "$work/other" 2> /dev/null)" 2> /dev/null || true
    wait 2> /dev/null || true
    ip netns del me 2> /dev/null || true
    ip netns del other 2> /dev/null || true
    rm -rf "$work"
    exit "$status"
}
trap finish EXIT
export LC_ALL=C.UTF-8

fail() { echo "nearby: $*" >&2; exit 1; }
me() { ip netns exec me "$@"; }
other() { nsenter --target "$(cat "$work/other")" --mount --uts --net "$@"; }
# Somebody who is no administrator.
nobody() { me setpriv --reuid=65534 --regid=65534 --clear-groups --bounding-set=-all "$@"; }
until_() {
    local what="$1" deadline=$((SECONDS + 20))
    shift
    until "$@" > /dev/null 2>&1; do
        [ "$SECONDS" -lt "$deadline" ] || fail "waited in vain: $what"
        sleep 0.1
    done
}
# What is given is a pattern.
# shellcheck disable=SC2053,SC2154
named() { local said; said="$("$@" "$program" name 2>&1)" || true; [[ "$said" == $pattern ]]; }
said() { grep -q -- "$2" "$work/said-$1"; }
# What the other one is told at a port of this one, or "refused".
ask() { { other timeout 2 ncat --recv-only "$1" "$2" 2> /dev/null || true; } | { read -r line || line=refused; echo "$line"; }; }

mount -o remount,rw /proc/sys
# Where it is in the image, and not in every other system.
[ -x /usr/bin/nft ] || ln -s "$(command -v nft)" /usr/bin/nft
mkdir -p /run/dbus /run/avahi-daemon /var/lib/jinx-nearby
rm -rf /run/dbus/* /run/avahi-daemon/* /run/jinx-nearby /var/lib/jinx-nearby/*
install -m 644 "$recipes/jinx-nearby/io.jinx.Nearby.conf" /usr/share/dbus-1/system.d/
install -D -m 644 -t /usr/share/polkit-1/actions "$recipes/jinx-nearby/io.jinx.Nearby.policy"
# Every program finds names as in the image.
hosts="$(grep '^hosts:' "$recipes/glibc-runtime/recipe.sh")"
sed -i "s/^hosts:.*/$hosts/" /etc/nsswitch.conf

ip netns add me
ip netns add other
ip link add name net0 netns me type veth peer name net0 netns other
ip netns exec other unshare --mount --uts sh -c "mount -t tmpfs tmpfs /run; mount -t tmpfs tmpfs /var/lib/jinx-nearby; mkdir -p /run/dbus /run/avahi-daemon; echo \$\$ > '$work/other'; exec sleep infinity" &
until_ "the other computer" test -s "$work/other"
for one in "me 10.9.0.2" "other 10.9.0.1"; do
    ip -n "${one% *}" link set lo up
    ip -n "${one% *}" address add "${one#* }/24" dev net0
    ip -n "${one% *}" link set net0 up
done

# The units, as far as they go without systemd: <who> and the title of their computer.
up() {
    local whose="$1"
    "$whose" sh -c 'mkdir -p /var/lib/jinx-nearby && echo "$1" > /var/lib/jinx-nearby/name' sh "$2"
    "$whose" "$program" prepare
    "$whose" nft -f "$recipes/jinx-nearby/nearby.nft"
    "$whose" nft -f "$recipes/nftables/firewall.nft"
    "$whose" dbus-daemon --system --nofork --nopidfile >> "$log" 2>&1 &
    until_ "the bus" "$whose" test -S /run/dbus/system_bus_socket
    avahi "$whose"
    "$whose" /usr/lib/polkit-1/polkitd --no-debug >> "$log" 2>&1 &
    "$whose" setpriv --bounding-set=-all,+net_admin --inh-caps=-all "$program" >> "$log" 2>&1 &
    until_ "the service" "$whose" "$program" name
}
# As its unit starts it, and anew.
avahi() {
    "$1" avahi-daemon -f /run/jinx-nearby/avahi.conf -k > /dev/null 2>&1 || true
    until_ "no Avahi" "$1" sh -c '! [ -e /run/avahi-daemon/pid ]'
    "$1" avahi-daemon -f /run/jinx-nearby/avahi.conf >> "$log" 2>&1 &
}

echo "-- each is found by its name, by every program"
up me "Ada’s Computer"
up other "Lab"
pattern=$'Ada’s Computer\tadas-computer.local' until_ "a name" named me
pattern=$'Lab\tlab.local' until_ "the other's name" named other
[[ "$(me getent ahostsv4 lab.local)" == "10.9.0.1 "* ]] || fail "the other is not found"
[[ "$(other getent ahostsv4 adas-computer.local)" == "10.9.0.2 "* ]] || fail "this one is not found"
[[ "$(me getent hosts adas-computer)" == *adas-computer* ]] || fail "it does not know itself"
if me getent hosts nobody.local; then fail "there is a computer that is not"; fi

echo "-- what is offered is found, for as long as it is"
nobody ncat -lk 8000 -c 'echo scores' &
me ncat -lk 8001 -c 'echo not theirs' &
until_ "who listens" me ncat -z 127.0.0.1 8000
until_ "who listens" me ncat -z 127.0.0.1 8001
[ "$(ask 10.9.0.2 8000)" = refused ] || fail "the firewall lets others in before"
# For others that are there already, and for the one who offers.
other "$program" list _scores._tcp > "$work/said-other" 2>&1 &
me "$program" list _scores._tcp > "$work/said-me" 2>&1 &
nobody "$program" offer Scores _scores._tcp 8000 version=1 > "$work/said-offer" 2>&1 &
until_ "the offer" said offer $'^offered\tScores$'
until_ "the offer at the other's" said other $'^there\tScores\tadas-computer.local\t8000\t10.9.0.2.*\tversion=1$'
until_ "the offer here" said me $'^there\tScores\t.*\town$'
[ "$(ask 10.9.0.2 8000)" = scores ] || fail "the offer is not reached"
[ "$(ask 10.9.0.2 8001)" = refused ] || fail "others get in where nothing is offered"

echo "-- two of a name are told apart"
other setpriv --reuid=65534 --regid=65534 --clear-groups ncat -lk 8000 -c 'echo theirs' &
until_ "who listens there" other ncat -z 127.0.0.1 8000
other "$program" offer Scores _scores._tcp 8000 > "$work/said-second" 2>&1 &
# Whoever had it first keeps it, unless both are as new: then it is settled between them.
until_ "one of each name" bash -c "
    last() { tac '$work/said-me' | grep -m 1 \$'^there\t'\"\$1\"\$'\t'; }
    [[ \$(last Scores) != *lab.local* || \$(last 'Scores #2') != *lab.local* ]] && [[ \"\$(last Scores) \$(last 'Scores #2')\" == *lab.local* ]]"

echo "-- nobody offers what is not theirs"
if nobody timeout 10 "$program" offer Mine _scores._tcp 8001 > "$work/why" 2>&1; then fail "another's port is offered"; fi
grep -q 'nothing of yours listens at port 8001' "$work/why" || fail "it is refused for another reason: $(cat "$work/why")"
if nobody timeout 10 "$program" name Mine > "$work/why" 2>&1; then fail "anyone calls this computer something else"; fi
[ "$(ask 10.9.0.2 8001)" = refused ] || fail "others get in where it was refused"

echo "-- who asks nobody does not look around"
if nobody sh -c 'echo x | ncat --udp --send-only 224.0.0.251 5353' 2> /dev/null; then fail "a program speaks mDNS by itself"; fi

echo "-- what ends is gone"
pkill -f "^$program offer Scores"
until_ "both gone" bash -c "grep -q \$'^gone\tScores\$' '$work/said-other' && grep -q \$'^gone\tScores #2\$' '$work/said-me'"
[ "$(ask 10.9.0.2 8000)" = refused ] || fail "the way in stays open"

echo "-- another computer has the name"
echo "Ada’s Computer" | other tee /var/lib/jinx-nearby/name > /dev/null
other "$program" prepare
other nft -f "$recipes/jinx-nearby/nearby.nft"
avahi other
pattern=$'Ada’s Computer\tadas-computer-2.local\ttaken' until_ "a name of its own" named other
[[ "$(me getent ahostsv4 adas-computer-2.local)" == "10.9.0.1 "* ]] || fail "it is not found by that"

echo "-- hidden, and finding others still"
# There is no systemd to start Avahi anew.
"$program" announce off > "$work/why" 2>&1 || true
"$program" prepare
me nft -f "$recipes/jinx-nearby/nearby.nft"
avahi me
pattern=$'Ada’s Computer\tnot announced' until_ "hidden" named me
until_ "the other is found" me getent ahostsv4 adas-computer-2.local
# What was said before is forgotten a second after it is taken back.
until_ "it is found no more" other sh -c '! getent hosts adas-computer.local'

echo "nearby: ok"
