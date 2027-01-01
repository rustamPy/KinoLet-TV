#!/usr/bin/env bash
# Gets the part of Apps2Samsung (GPL-3.0) that talks to the TV and makes the certificate into
# installer/.engine, always the same checked commit. Run once before building.
set -euo pipefail
cd "$(dirname "$0")"
COMMIT=896c53eb2b80156e573431f54e686f5d27655c4d # v3.3.1
if [ "$(git -C .engine rev-parse HEAD 2>/dev/null || true)" = "$COMMIT" ]; then echo "engine: ready"; exit 0; fi
if [ -e .engine ]; then echo "installer/.engine is another version: remove it and run this again" >&2; exit 1; fi
git init -q .engine
cd .engine
git remote add origin https://github.com/Apps2Samsung/Apps2Samsung.git
git sparse-checkout set Apps2Samsung.Core Apps2Samsung.Desktop/Assets/TizenProfile
git fetch -q --depth 1 --filter=blob:none origin "$COMMIT"
git checkout -q "$COMMIT"
echo "engine: $COMMIT"
