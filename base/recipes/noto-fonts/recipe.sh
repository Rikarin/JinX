# shellcheck shell=bash
# The scripts and signs that Inter and DejaVu do not draw, and emoji in color.
#
# Anbu takes a letter that an application's own typeface lacks from the first of
# these that has it, without the application's doing. The folders are Debian's,
# where Platform looks.

_noto_faces=(Arabic Armenian Bengali Cherokee Devanagari Ethiopic Georgian Gujarati
             Gurmukhi Hebrew Kannada Khmer Lao Malayalam Myanmar Oriya Sinhala
             Symbols Symbols2 Tamil Telugu Thai)

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="noto-arabic noto-armenian noto-bengali noto-cherokee noto-devanagari
                      noto-ethiopic noto-georgian noto-gujarati noto-gurmukhi noto-hebrew
                      noto-kannada noto-khmer noto-lao noto-malayalam noto-myanmar noto-oriya
                      noto-sinhala noto-symbols noto-symbols2 noto-tamil noto-telugu noto-thai
                      noto-cjk noto-emoji noto-license"
RECIPE_DEPENDS=""

jinx_build() {
    local face fonts="$DESTDIR/usr/share/fonts" file
    # One weight of each: a bold is drawn from it, and each script has as much to
    # load at the start of every application.
    for face in "${_noto_faces[@]}"; do
        file="$(jinx-fetch "noto-${face,,}")"
        install -D -m 644 "$file" "$fonts/truetype/noto/NotoSans$face-Regular.ttf"
    done
    file="$(jinx-fetch noto-emoji)"
    install -D -m 644 "$file" "$fonts/truetype/noto/NotoColorEmoji.ttf"
    file="$(jinx-fetch noto-cjk)"
    install -D -m 644 "$file" "$fonts/opentype/noto/NotoSansCJK-Regular.ttc"
    file="$(jinx-fetch noto-license)"
    install -D -m 644 "$file" "$DESTDIR/usr/share/licenses/noto-fonts/LICENSE"
}

jinx_check() {
    local face magic fonts="$DESTDIR/usr/share/fonts"
    for face in "${_noto_faces[@]/#/NotoSans}"; do
        magic="$(od -An -tx1 -N4 "$fonts/truetype/noto/$face-Regular.ttf" | tr -d ' \n')"
        [ "$magic" = '00010000' ] \
            || { echo "noto-fonts: $face-Regular.ttf starts '$magic', not a plain TrueType outline" >&2; return 1; }
    done
    magic="$(od -An -tx1 -N4 "$fonts/opentype/noto/NotoSansCJK-Regular.ttc" | tr -d ' \n')"
    [ "$magic" = '74746366' ] \
        || { echo "noto-fonts: NotoSansCJK-Regular.ttc starts '$magic', not a collection" >&2; return 1; }
    magic="$(grep -c CBDT "$fonts/truetype/noto/NotoColorEmoji.ttf")"
    [ "$magic" -gt 0 ] || { echo 'noto-fonts: the emoji have no pictures' >&2; return 1; }
}
