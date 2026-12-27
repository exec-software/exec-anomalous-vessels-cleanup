#!/usr/bin/env bash
# Copyright (C) MMVIII - MMXXVI Execute Software.  All rights reserved.
# SPDX-License-Identifier: MIT
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")/.." && pwd -P)
sdk=$(cd "${NIL_SDK:-$root/.execute/djinn-runtime/nil-sdk/bin}" && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/anomalous-cleanup.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
work=$(cd "$work" && pwd -P)
cd "$work"
compile() {
  "$sdk/nilcompiler" --quiet --no-bundle -I "$sdk/nilstd" -I "$root/code" -o "$work/$1.nil" "$root/$2"
}
run() {
  local program="$1"
  shift
  "$sdk/nilinterpreter" --no-ai --strict-bounds --memory-mode=safe "$work/$program.nil" -- "$@"
}
compile console code/main.ny
if [[ ${1:-} != smoke ]]; then
  run console "$@"
  exit
fi
[[ $# == 1 ]] || exit 2
compile test tests/cleanup.ny
mkdir profile
profile="$work/profile"
file="$profile/cleanup.bin"
run test seed "$profile"
cp "$file" before
run console preview "$profile" | grep -Fx '16389 B selected'
run console preview "$profile" --include-trash | grep -Fx '16395 B selected (6 B trash)'
run console review "$profile" </dev/null | grep -Fx 'Cancelled'
cmp "$file" before
blocks_before=$(stat -c %b "$file")
printf 'CLEAN\n' | run console review "$profile" | grep -Fx 'Removed 16389 B'
blocks_after=$(stat -c %b "$file")
[[ $(stat -c %s "$file") == 105 ]]
echo "Allocated 512-byte blocks before and after cleanup: $blocks_before -> $blocks_after"
run test schedule "$profile"
run test reopen "$profile"
run test stale "$profile"
cp "$file" good
for case in link extra corrupt permissions; do
  case "$case" in
    link) mv "$file" original; ln -s "$work/original" "$file" ;;
    extra) ln "$file" extra ;;
    corrupt) printf 'x' >> "$file" ;;
    permissions) chmod 0644 "$file" ;;
  esac
  if run console preview "$profile"; then echo "Accepted unsafe $case" >&2; exit 1; fi
  rm "$file"
  cp good "$file"
done
echo 'Cleanup checks passed'
