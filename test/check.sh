#!/bin/sh
# Loads homemade.lua into a throwaway Rex config and checks that its six
# actions load without errors, with the right names and titles. Changes
# nothing in your own config.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
rex=${REX:-rex}
command -v "$rex" >/dev/null 2>&1 || rex="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$here/homemade.lua" "$tmp/homemade.lua"

# check <name> <setup options> <lua pattern every action name must match>
#       <lua pattern every title must match>
check() {
  cat > "$tmp/init.lua" <<EOF
local seen = {}
local real = rex.action
rex.action = function(def)
  assert(def.name:match("$3"), "bad name: " .. def.name)
  assert(def.title:match("$4"), "bad title: " .. def.title)
  seen[#seen + 1] = def.name
  return real(def)
end
require("homemade").setup{ $2 }
rex.action = real
table.sort(seen)
print("names: " .. table.concat(seen, " "))
EOF
  out=$("$rex" config check "$tmp/init.lua") || { echo "$out"; echo "FAIL ($1): config has errors" >&2; exit 1; }
  echo "$out" | grep -q '^actions: 6$' || { echo "$out"; echo "FAIL ($1): expected 6 actions" >&2; exit 1; }
  echo "$out" | grep -q '^bindings: 1$' || { echo "$out"; echo "FAIL ($1): expected 1 binding" >&2; exit 1; }
  echo "ok ($1): 6 actions, 1 binding"
}

keys='keys = { open = "cmd+shift+h" }'
check default "$keys" '^homemade_[a-z0-9_]+_[a-z_]+$' '^Homemade %(.+%): '
check label "label = \"Tunç's Box 2\", $keys" '^homemade_tun_s_box_2_[a-z_]+$' "^Homemade %(Tunç's Box 2%): "
check plain "names = \"plain\", label = \"x\", $keys" '^homemade_[a-z_]+$' '^Homemade %(x%): '
# plain names are exactly the old six
cat > "$tmp/init.lua" <<'EOF'
local want = { homemade_open = 1, homemade_wake = 1, homemade_sleep = 1,
  homemade_new_vm = 1, homemade_new_sandbox = 1, homemade_link = 1 }
local real = rex.action
rex.action = function(def) assert(want[def.name], "unexpected: " .. def.name) want[def.name] = nil return real(def) end
require("homemade").setup{ names = "plain" }
rex.action = real
assert(next(want) == nil, "missing: " .. tostring(next(want)))
EOF
"$rex" config check "$tmp/init.lua" >/dev/null || { echo "FAIL (plain): names differ from homemade_open etc." >&2; exit 1; }
echo "ok (plain): homemade_open, _wake, _sleep, _new_vm, _new_sandbox, _link"
