# shellcheck shell=bash
# Inter, the typeface of the interface.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="inter"
RECIPE_DEPENDS=""

jinx_build() {
    local archive face dir="$DESTDIR/usr/share/fonts/truetype/inter"
    archive="$(jinx-fetch inter)"
    unzip -q "$archive" -d "$BUILDDIR/inter"
    # The weights Den's sheets name, of the static files: Platform has a bold
    # and an italic from files of their own.
    for face in Inter-Regular Inter-Medium Inter-SemiBold Inter-Bold Inter-Italic Inter-BoldItalic; do
        install -D -m 644 "$BUILDDIR/inter/extras/ttf/$face.ttf" "$dir/$face.ttf"
    done
    install -D -m 644 "$BUILDDIR/inter/LICENSE.txt" "$DESTDIR/usr/share/licenses/inter/LICENSE"
}

jinx_check() {
    # What Platform looks for by its path, and a plain TrueType outline.
    local face magic
    for face in Inter-Regular Inter-Bold Inter-Italic Inter-BoldItalic; do
        magic="$(od -An -tx1 -N4 "$DESTDIR/usr/share/fonts/truetype/inter/$face.ttf" | tr -d ' \n')"
        [ "$magic" = '00010000' ] \
            || { echo "inter: $face.ttf starts '$magic', not a plain TrueType outline" >&2; return 1; }
    done
}
