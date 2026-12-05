#!/bin/bash
# Inspect native thermometry candidates without retaining APK contents in the repository.
set -euo pipefail
mode=summary
if [[ ${1:-} == --disassembly ]]; then
  mode=disassembly
  shift
fi
if [[ $# != 1 || ! -f "$1" ]]; then
  echo "Usage: $0 [--disassembly] /path/to/InfraredThermalImager.apk" >&2
  exit 2
fi
command -v xcrun >/dev/null
command -v unzip >/dev/null
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT
unzip -p "$1" lib/arm64-v8a/libUVCCamera.so > "$tmp_dir/libUVCCamera.so"
if [[ ! -s "$tmp_dir/libUVCCamera.so" ]]; then
  echo 'ARM64 libUVCCamera.so missing or empty' >&2
  exit 1
fi
if [[ "$mode" == disassembly ]]; then
  # Redirect this output to a private local file; it contains proprietary code.
  xcrun llvm-objdump -d --demangle "$tmp_dir/libUVCCamera.so"
  exit 0
fi
printf '%s\n' 'APK and library SHA-256:'
shasum -a 256 "$1" "$tmp_dir/libUVCCamera.so"
printf '\n%s\n' 'Relevant dynamic symbols:'
xcrun llvm-nm -D "$tmp_dir/libUVCCamera.so" | grep -E 'adValueArray2FloatTempArray|do_temperature_callback|thermometrySearch|adValue2TempData_TINYC' || true
printf '\n%s\n' 'Disassembly references (indirect calls may not be identifiable):'
xcrun llvm-objdump -d --demangle "$tmp_dir/libUVCCamera.so" | grep -E '^[[:xdigit:]]+ <(FrameImage::do_temperature_callback|FrameImage::adValueArray2FloatTempArray|UVCPreviewIR::do_temperature_callback|adValue2TempData_TINYC)|<thermometrySearch@plt>|<_ZN10FrameImage23do_temperature_callback.*@plt>|<_ZN10FrameImage17setTempCorrection.*@plt>' || true
