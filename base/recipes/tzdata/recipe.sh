# shellcheck shell=bash
# tzdata — the time zones of the world, as /usr/share/zoneinfo.
#
# Compiled here by the zic of the same release: the build container's own
# would be an input nothing pins.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="tzcode tzdata"
RECIPE_DEPENDS=""

jinx_build() {
    local zones="$DESTDIR/usr/share/zoneinfo"
    tar xf "$(jinx-fetch tzcode)"
    tar xf "$(jinx-fetch tzdata)"
    # For the build machine, so not with the target's $CC and flags.
    env -u CFLAGS -u CPPFLAGS -u LDFLAGS make CC=cc zic tzdata.zi

    # Without the transitions a rule at the end of the file already gives: a
    # fifth of the size, and what glibc and Sable read.
    install -d "$zones"
    ./zic -b slim -d "$zones" tzdata.zi
    # The names, for a list of them and for a choice by country and place.
    install -m 644 tzdata.zi zone1970.tab iso3166.tab "$zones/"
}

jinx_check() {
    local zones="$DESTDIR/usr/share/zoneinfo" zone
    for zone in UTC Europe/Prague America/New_York Asia/Kathmandu US/Pacific; do
        [ "$(head -c 4 "$zones/$zone")" = TZif ] \
            || { echo "tzdata: no zone $zone" >&2; return 1; }
    done
    [ "$(tail -n 1 "$zones/Asia/Kathmandu")" = '<+0545>-5:45' ] \
        || { echo 'tzdata: the clocks of Asia/Kathmandu are wrong' >&2; return 1; }
}
