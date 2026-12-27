#!/usr/bin/env bash
# Copyright (C) MMVIII - MMXXVI Execute Software.  All rights reserved.
# SPDX-License-Identifier: MIT
set -euo pipefail
umask 077
[[ $# == 0 ]] || { echo 'Usage: scripts/atoma.sh' >&2; exit 2; }
root=$(cd "$(dirname "$0")/.." && pwd -P)
sdk=$(cd "${NIL_SDK:-$root/.execute/djinn-runtime/nil-sdk/bin}" && pwd -P)
kit=$(cd "${DIMENSION_DIR:-$root/../exec-anomalous-dimension}" && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/cleanup-atoma.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
work=$(cd "$work" && pwd -P)
mkdir "$work/profile"
cd "$work"
NIL_SDK="$sdk" "$kit/dimension" stage "$work/include" anomalous.cleanup >/dev/null
"$sdk/nilcompiler" -q --no-bundle -I "$work/include" -I "$sdk" -I "$root/code" \
  -o "$work/check.nil" "$root/tests/atoma.ny"
"$sdk/nilinterpreter" --no-ai --strict-bounds --memory-mode=safe "$work/check.nil" -- \
  "$root/code/cleanup.nildata" "$work/profile" > "$work/result"
grep -Fx 'Atoma cleanup passed with a private profile, scoped approvals and one-use tickets' "$work/result"
