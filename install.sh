#!/usr/bin/env bash
# Install rex-kit — copy kit.lua + snippets.lua ke ~/.config/rex
# Pakai: bash install.sh   (REX_DIR=/path lain juga bisa)
set -euo pipefail

REX_DIR="${REX_DIR:-$HOME/.config/rex}"
SRC="$(cd "$(dirname "$0")" && pwd)"

mkdir -p "$REX_DIR"
cp "$SRC/kit.lua" "$REX_DIR/kit.lua"
cp "$SRC/snippets.lua" "$REX_DIR/snippets.lua"
if [ ! -f "$REX_DIR/init.lua" ]; then
  printf 'require("kit")\n' > "$REX_DIR/init.lua"
fi

echo "rex-kit ter-install ke $REX_DIR — restart Rex buat aktif."
echo "Update: git pull + bash install.sh lagi."
