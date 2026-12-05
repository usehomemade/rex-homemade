#!/bin/sh
# Loads homemade.lua into a throwaway Rex config and checks that its six
# actions load without errors. Changes nothing in your own config.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
rex=${REX:-rex}
command -v "$rex" >/dev/null 2>&1 || rex="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$here/homemade.lua" "$tmp/homemade.lua"
echo 'require("homemade").setup{ keys = { open = "cmd+shift+h" } }' > "$tmp/init.lua"
out=$("$rex" config check "$tmp/init.lua")
echo "$out" | grep -q '^actions: 6$' || { echo "$out"; echo "FAIL: expected 6 actions" >&2; exit 1; }
echo "$out" | grep -q '^bindings: 1$' || { echo "$out"; echo "FAIL: expected 1 binding" >&2; exit 1; }
echo "ok: 6 actions, 1 binding"
