#!/bin/bash
# Run from a clean checkout. Optional test names are validated before invoking Xcode.
set -euo pipefail
cd "$(dirname "$0")/.."
exec python3 tools/native.py "${1:-engine mac iphone ipad}" "${2:-}"
