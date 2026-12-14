#!/bin/bash
# Build or test the portable engine on Linux (used from Windows through WSL).
# Usage: tools/linux.sh swift test
set -e
export PATH=~/toolchains/usr/bin:$PATH
SRC="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p ~/aegis-build
rsync -a --delete --exclude .build --exclude .git "$SRC/" ~/aegis-build/
cd ~/aegis-build
"$@"
