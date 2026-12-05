#!/bin/sh
# Build the diagnostic and enumerate both USB/UVC and AVFoundation devices.
set -u
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd) || exit 1
build_dir=${TMPDIR:-/tmp}/thermal-usb-diagnostic-build
mkdir -p "$build_dir" || exit 1
if ! pkg-config --exists libusb-1.0 libuvc; then
    echo 'libusb-1.0 and libuvc development packages are required (pkg-config).' >&2
    exit 1
fi
# pkg-config emits compiler and linker flags as separate arguments.
# shellcheck disable=SC2046
cc -std=c11 -Wall -Wextra -Werror -o "$build_dir/usb_diagnostic" "$root/scripts/usb_diagnostic.c" $(pkg-config --cflags --libs libusb-1.0 libuvc) || exit 1
CLANG_MODULE_CACHE_PATH="$build_dir/cache" swiftc -module-cache-path "$build_dir/cache" "$root/scripts/list_cameras.swift" -o "$build_dir/list_cameras" || exit 1
printf '%s\n' '=== USB / UVC ==='
"$build_dir/usb_diagnostic" "$@"
usb_status=$?
printf '%s\n' '=== AVFoundation video devices ==='
"$build_dir/list_cameras"
av_status=$?
if [ "$usb_status" -ne 0 ] || [ "$av_status" -ne 0 ]; then exit 1; fi
