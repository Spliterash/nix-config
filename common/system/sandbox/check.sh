#!/usr/bin/env bash
set -euo pipefail

dir=$(dirname "$(realpath "$0")")
root=$(realpath "$dir/../../..")
paths=$(nix build --no-link --print-out-paths "$root#sandbox-probe" "$root#sandbox-probe.tools")
mapfile -t outputs <<<"$paths"
probe=${outputs[0]}/bin/sandbox-probe
host=${outputs[1]}/bin/sandbox-probe

exec "$host" python3 "$dir/check.py" "$probe"
