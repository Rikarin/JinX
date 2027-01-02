#!/bin/bash
# The service with the real CUPS and the system's configuration of it, and a made-up
# printer that is another computer, at a cable with nothing else at it. Each is a network
# namespace (see src/Nearby/tests/nearby.sh), so this takes CAP_NET_ADMIN and
# CAP_SYS_ADMIN, and is run in a container of its own (scripts/test-compositor.sh).
#
#   printing.sh <jinx-printing> <jinx-nearby> <ippeveprinter> <base/recipes>
set -euo pipefail
program="$(realpath "$1")" nearby="$(realpath "$2")" printer="$(realpath "$3")" recipes="$(realpath "$4")"
work="$(mktemp -d)"
log="$work/log"
chmod 755 "$work"

finish() {
    local status=$?
    trap - EXIT
    [ "$status" = 0 ] || { echo "-- what it says"; cat "$work"/said-* 2> /dev/null || true; echo "-- the printer"; grep -v '^    ' "$work/printer" | tail -n 15 || true; echo "-- CUPS"; tail -n 30 "$work/cups-log" || true; echo "-- the log"; grep -v "interface\|Registering\|Success\|Found user" "$log" | tail -n 40 || true; }
    # shellcheck disable=SC2046
    kill $(jobs -p) 2> /dev/null || true
    pkill -x cupsd || true
    kill "$(cat "$work/other" 2> /dev/null)" 2> /dev/null || true
    wait 2> /dev/null || true
    ip netns del me 2> /dev/null || true
    ip netns del other 2> /dev/null || true
    rm -rf "$work"
    exit "$status"
}
trap finish EXIT
export LC_ALL=C.UTF-8

fail() { echo "printing: $*" >&2; exit 1; }
me() { ip netns exec me "$@"; }
other() { nsenter --target "$(cat "$work/other")" --mount --uts --net "$@"; }
# As one of this computer's users, whose session has a bus.
user() {
    local name="$1"
    shift
    me setpriv --reuid="$name" --regid="$name" --init-groups --bounding-set=-all env DBUS_SESSION_BUS_ADDRESS="unix:path=$work/$name/bus" "$@"
}
until_() {
    local what="$1" deadline=$((SECONDS + 40))
    shift
    until "$@" > /dev/null 2>&1; do
        [ "$SECONDS" -lt "$deadline" ] || fail "waited in vain: $what"
        sleep 0.1
    done
}
said() { grep -q -- "$2" "$work/said-$1"; }
jobs_of() { user "$1" "$program" jobs; }
# The printed pages of a job are kept by the printer: how many of them there are.
pages() {
    python3 - "$1" <<'P'
import sys
data = open(sys.argv[1], "rb").read()
# PWG raster: a header of 1796 bytes a page, and lines that are packed.
assert data[:4] == b"RaS2", data[:8]
at, pages = 4, 0
while at < len(data):
    header = data[at:at + 1796]
    number = lambda byte: int.from_bytes(header[byte:byte + 4], "big")
    width, height, size = number(372), number(376), number(388) // 8
    at, pages, y = at + 1796, pages + 1, 0
    while y < height:
        y += data[at] + 1
        at, x = at + 1, 0
        while x < width:
            code = data[at]
            at += 1
            if code < 128:
                x, at = x + code + 1, at + size
            else:
                x, at = x + 257 - code, at + size * (257 - code)
print(pages, width, height, size)
P
}

mount -o remount,rw /proc/sys
mkdir -p /run/dbus /run/avahi-daemon /run/cups /var/lib/jinx-nearby /var/spool/cups /var/cache/cups /var/lib/cups
rm -rf /run/dbus/* /run/avahi-daemon/* /run/cups/* /var/spool/cups/* /var/cache/cups/* /var/lib/cups/* /run/jinx-nearby /var/lib/jinx-nearby/*
mkdir -p /var/spool/cups/tmp /var/lib/cups/ssl
chown root:lp /var/spool/cups /var/spool/cups/tmp /var/cache/cups /run/cups
chmod 710 /var/spool/cups
chmod 1770 /var/spool/cups/tmp
install -m 644 "$recipes/jinx-nearby/io.jinx.Nearby.conf" /usr/share/dbus-1/system.d/
install -D -m 644 -t /usr/share/polkit-1/actions "$recipes/jinx-nearby/io.jinx.Nearby.policy"
hosts="$(grep '^hosts:' "$recipes/glibc-runtime/recipe.sh")"
sed -i "s/^hosts:.*/$hosts/" /etc/nsswitch.conf
for name in ada bob; do
    id "$name" > /dev/null 2>&1 || useradd "$name"
    install -d -o "$name" -g "$name" "$work/$name"
done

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
up() {
    local whose="$1"
    "$whose" sh -c 'mkdir -p /var/lib/jinx-nearby && echo "$1" > /var/lib/jinx-nearby/name' sh "$2"
    "$whose" "$nearby" prepare
    "$whose" dbus-daemon --system --nofork --nopidfile >> "$log" 2>&1 &
    until_ "the bus" "$whose" test -S /run/dbus/system_bus_socket
    "$whose" avahi-daemon -f /run/jinx-nearby/avahi.conf >> "$log" 2>&1 &
    until_ "Avahi" "$whose" test -e /run/avahi-daemon/pid
}
up me "Ada’s Computer"
up other "Printer"
me "$nearby" >> "$log" 2>&1 &
# Only what a user may reach is let in, and a printer is asked, and asks nothing.
me nft -f "$recipes/nftables/firewall.nft"

# As its unit starts it, but for the socket, which systemd gives it.
cp "$recipes"/cups/jinx/cups{d,-files}.conf "$work/"
echo 'Listen /run/cups/cups.sock' >> "$work/cupsd.conf"
# There is no journal here.
sed -i "s|^ErrorLog.*|ErrorLog $work/cups-log|" "$work/cups-files.conf"
me cupsd -t -c "$work/cupsd.conf" -s "$work/cups-files.conf" > "$work/said-check" 2>&1 || fail "cupsd does not take its configuration"
me cupsd -f -c "$work/cupsd.conf" -s "$work/cups-files.conf" >> "$log" 2>&1 &
until_ "CUPS" test -S /run/cups/cups.sock
for name in ada bob; do
    user "$name" dbus-daemon --session --nofork --nopidfile --address="unix:path=$work/$name/bus" >> "$log" 2>&1 &
    until_ "$name's bus" test -S "$work/$name/bus"
    user "$name" "$program" >> "$log" 2>&1 &
    until_ "$name's service" jobs_of "$name"
done

# Three pages.
python3 - "$work/three.pdf" <<'P'
import sys
parts = [b"<</Type/Catalog/Pages 2 0 R>>", b"<</Type/Pages/Count 3/Kids[3 0 R 5 0 R 7 0 R]>>"]
for page in range(3):
    drawn = b"1 0 0 rg %d 300 100 100 re f" % (100 + 50 * page)
    parts += [b"<</Type/Page/Parent 2 0 R/Resources<<>>/MediaBox[0 0 595 842]/Contents %d 0 R>>" % (4 + 2 * page), b"<</Length %d>>stream\n%s\nendstream" % (len(drawn), drawn)]
out, at = b"%PDF-1.4\n", []
for number, part in enumerate(parts):
    at.append(len(out))
    out += b"%d 0 obj\n%s\nendobj\n" % (number + 1, part)
end = len(out)
out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(parts) + 1) + b"".join(b"%010d 00000 n \n" % one for one in at)
out += b"trailer<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF\n" % (len(parts) + 1, end)
open(sys.argv[1], "wb").write(out)
P
chmod 644 "$work/three.pdf"

echo "-- a printer is found by itself, and says what it can do"
user ada "$program" printers > "$work/said-ada" 2>&1 &
mkdir "$work/printed" "$work/keys"
other "$printer" -K "$work/keys" -k -d "$work/printed" -p 8631 -M Acme -m "Laser 200" -l "Second floor" -2 -s 20,10 -f image/pwg-raster "Ada's Printer" > "$work/printer" 2>&1 &
made=$!
until_ "the printer" said ada $'^Ada\'s Printer\tAcme Laser 200\tipps\\?://printer.local:8631/ipp/print\tusable$'
address="$(grep "^Ada's Printer" "$work/said-ada" | tail -n 1 | cut -f 3)"
user ada "$program" details "$address" > "$work/said-details" 2>&1 || fail "it does not say what it can do"
said details $'^color\ttrue$' || fail "it has color"
said details $'^two sides\ttrue$' || fail "it has both sides"
said details $'^na_letter_8.5x11in\tUS Letter\t21590x27940' || fail "it has US Letter"

echo "-- what is printed comes out there"
job="$(user ada "$program" print "Ada's Printer" "$address" "$work/three.pdf" 2-3)"
[[ "$job" =~ ^[0-9]+$ ]] || fail "it is not printed: $job"
until_ "the job's end" bash -c "! grep -q . <<< \"\$(ls '$work/printed' | grep -v 'pwg\|ras')\" && ls '$work/printed' | grep ."
done_() { [ -z "$(jobs_of ada)" ]; }
until_ "nothing left to print" done_
file="$(ls "$work/printed"/*)"
[[ "$(pages "$file")" == "2 "* ]] || fail "it is not the two pages that were ordered: $(pages "$file")"

echo "-- who prints is nobody else's business"
# It waits for a printer that is away.
kill "$made" && wait "$made" 2> /dev/null || true
pkill -f "^$printer" || true
until_ "no printer" bash -c "! pgrep -f '^$printer'"
job="$(user ada "$program" print "Ada's Printer" "$address" "$work/three.pdf")" || fail "what was found before waits for its printer"
waits() { [[ "$(jobs_of ada)" == "$job"$'\t'*$'\tAda\'s Printer\tthree.pdf' ]]; }
until_ "the job waits" waits
[ -z "$(jobs_of bob)" ] || fail "another user sees what is printed"
bob() { me setpriv --reuid=bob --regid=bob --init-groups env "$@"; }
queue="$(me lpstat -e | head -n 1)"
# Also where they say that they are Ada, which CUPS' own programs let anyone.
for name in bob ada; do
    bob lpstat -U "$name" -o < /dev/null > "$work/said-bob" 2>&1 || true
    if said bob "$name's" || said bob three || said bob "$queue.*ada"; then fail "CUPS tells another user what is printed"; fi
    bob cancel -U "$name" "$queue-$job" < /dev/null > "$work/said-cancel" 2>&1 || true
    bob CUPS_USER="$name" cancel -a -u ada < /dev/null > "$work/said-cancel" 2>&1 || true
done
user bob "$program" cancel "$job" || true
waits || fail "another user cancels it"

echo "-- nobody sets CUPS up otherwise"
for attempt in "lpadmin -p Mine -E -v ipp://10.9.0.1:1/ipp/print" "cupsctl WebInterface=yes" "cupsdisable $queue"; do
    command -v "${attempt%% *}" > /dev/null || continue
    # shellcheck disable=SC2086
    if me setpriv --reuid=ada --regid=ada --init-groups timeout 10 $attempt < /dev/null > "$work/said-attempt" 2>&1; then fail "a user does: $attempt"; fi
done

echo "-- what is canceled is gone"
user ada "$program" cancel "$job"
until_ "the job is gone" done_

echo "printing: ok"
