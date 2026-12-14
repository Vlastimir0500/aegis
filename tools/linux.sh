#!/bin/bash
# Run against the actual checkout. Keep Linux compiler products off the Windows mount.
set -euo pipefail
export PATH="$HOME/toolchains/usr/bin:$HOME/.local/share/swiftly/bin:$PATH"
cd "$(dirname "$0")/.."
if [[ $# == 0 ]]; then
  exec python3 tools/local.py
fi
exec "$@"
