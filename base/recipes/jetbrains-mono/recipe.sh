# shellcheck shell=bash
# JetBrains Mono, the fixed-pitch typeface, without ligatures (NL).

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="jetbrains-mono"
RECIPE_DEPENDS=""

jinx_build() {
    local archive face dir="$DESTDIR/usr/share/fonts/truetype/jetbrains-mono"
    archive="$(jinx-fetch jetbrains-mono)"
    unzip -q "$archive" -d "$BUILDDIR/jetbrains-mono"
    # The weights Den's sheets name, of the static files: Platform has a bold
    # and an italic from files of their own.
    for face in JetBrainsMonoNL-Regular JetBrainsMonoNL-Medium JetBrainsMonoNL-Bold JetBrainsMonoNL-Italic JetBrainsMonoNL-BoldItalic; do
        install -D -m 644 "$BUILDDIR/jetbrains-mono/fonts/ttf/$face.ttf" "$dir/$face.ttf"
    done
    install -D -m 644 "$BUILDDIR/jetbrains-mono/OFL.txt" "$DESTDIR/usr/share/licenses/jetbrains-mono/LICENSE"
}

jinx_check() {
    # What Platform looks for by its path, and a plain TrueType outline.
    local face magic
    for face in JetBrainsMonoNL-Regular JetBrainsMonoNL-Bold JetBrainsMonoNL-Italic JetBrainsMonoNL-BoldItalic; do
        magic="$(od -An -tx1 -N4 "$DESTDIR/usr/share/fonts/truetype/jetbrains-mono/$face.ttf" | tr -d ' \n')"
        [ "$magic" = '00010000' ] \
            || { echo "jetbrains-mono: $face.ttf starts '$magic', not a plain TrueType outline" >&2; return 1; }
    done
}
