# shellcheck shell=bash
# jinx-libraries — what our programs share, as shared libraries: Sable's own,
# Anbu, Platform, and the packages of src/ that more than one program uses.
#
# Sable promises no stable binary interface. The key in a library's file name
# says what it was made of and by which compiler, a program asks for it by that
# name, and all of the image is built by one compiler: what does not go together
# is not found, rather than run.

RECIPE_SOURCE=""
RECIPE_EXTRA_SOURCES="anbu platform clients"
RECIPE_SABLE="JinX Theme Bundle Folders Readings Wire DBus ServiceHost DBusTesting Services SettingsStore Accounts Approval FileWork WorkProgress Glance GlancePanel Sandbox CalculatorEngine"
RECIPE_DEPENDS="glibc-runtime llvm-runtime libxcrypt sqlite"

jinx_build() {
    jinx_sable_packages anbu=https://github.com/SableLang/Anbu \
                        platform=https://github.com/SableLang/Platform \
                        clients=https://github.com/SableLang/Clients
    local package
    for package in JinX Bundle Folders Readings Wire ServiceHost Accounts Approval FileWork WorkProgress Glance GlancePanel Sandbox SettingsStore CalculatorEngine; do
        jinx_sable_libraries "$package" "$DESTDIR/usr/lib"
    done
}

jinx_check() {
    local machine library header needed lib name
    case "$JINX_ARCH" in arm64) machine=AArch64 ;; x86_64) machine=X86-64 ;; esac
    for library in "$DESTDIR"/usr/lib/lib*.so; do
        header="$(llvm-readelf --file-header "$library")"
        [[ "$header" == *"$machine"* ]] \
            || { echo "jinx-libraries: ${library##*/} has the wrong machine type" >&2; return 1; }
        needed="$(llvm-readelf --needed-libs "$library" | grep '\.so')"
        for lib in $needed; do
            [ -e "$DESTDIR/usr/lib/$lib" ] || [ -e "$SYSROOT/usr/lib/$lib" ] \
                || { echo "jinx-libraries: ${library##*/} needs $lib, which is not there" >&2; return 1; }
        done
    done
    for name in sable-std anbu platform jinx theme; do
        compgen -G "$DESTDIR/usr/lib/lib$name-*.so" > /dev/null \
            || { echo "jinx-libraries: no library of $name" >&2; return 1; }
    done
}
