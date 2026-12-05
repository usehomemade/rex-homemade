-- rex-homemade: open, wake and sleep your Homemade VMs from the Rex command palette.
--
--   require("homemade").setup()                        -- defaults below
--   require("homemade").setup{ cli = "homemade-next" } -- another CLI or a full path
--   require("homemade").setup{ keys = { open = "cmd+shift+h" } }
--   require("homemade").setup{ label = "Work Mac" }       -- name shown in titles
--   require("homemade").setup{ names = "plain" }          -- homemade_open etc.
--
-- Every action runs the homemade CLI on the machine that runs your Rex server
-- (your Mac). The plugin holds no token and makes no network calls of its own.

local M = {}

M.defaults = {
  cli = "homemade",       -- the CLI's name or full path
  category = "Homemade",  -- the command palette group
  label = nil,            -- this machine's name in titles; nil uses the host name
  names = "unique",       -- "unique": homemade_<label>_open; "plain": homemade_open
  open_in = "tab",        -- "tab" or "split"
  orgs = nil,             -- list of team slugs to show; nil shows every team
  keys = {                -- false leaves an action unbound
    open = false,
    wake = false,
    sleep = false,
    new_vm = false,
    new_sandbox = false,
    link = false,
  },
}

local TERMINAL = "com.superlogical.terminal.shell"
local HOME = os.getenv("HOME") or ""
-- The Rex server's PATH is short on macOS, so look where installers put the CLI.
local DIRS = { HOME .. "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin" }

-- Runs in the new tab: wait until SSH answers (a waking VM refuses it for a
-- few seconds), then become the SSH session. A refused key is not a waking
-- VM, so that stops at once with the command that fixes it.
local OPEN_SCRIPT = [==[
cli=$1 id=$2 name=$3 show=$4 host=$5 n=0 start=$(date +%s)
err=$(mktemp "${TMPDIR:-/tmp}/homemade-open.XXXXXX") || exit 1
trap 'rm -f "$err"; exit 1' HUP INT TERM
dot() {
  n=$((n + 1))
  [ "$n" -eq 1 ] && printf 'Waiting for %s to be ready' "$name"
  printf '.'
}
late() { [ $(($(date +%s) - start)) -ge 300 ]; }
stop() {
  rm -f "$err"
  printf 'Press Enter to close this tab.'
  read -r _
  exit 1
}
# The SSH route is written when the VM reaches "running". A try before that
# gets a "not found" that the edge keeps for about a minute, so wait for
# "running" first. The VM's state is the first "state" after "vm":{ in the
# JSON (sandboxes answer vm get too). No state read: go on to the SSH tries.
while :; do
  state=$("$cli" vm get "$id" --json --no-input </dev/null 2>/dev/null | tr -d '\n' |
    sed 's/.*"vm":{//' | grep -o '"state":"[^"]*"' | head -n 1 | sed 's/.*:"//; s/"$//')
  case $state in
    running|"") break ;;
    stopped|failed)
      [ "$n" -gt 0 ] && printf '\n'
      printf '%s is %s. It cannot start from here.\n' "$name" "$state"
      stop ;;
  esac
  if late; then
    printf '\n%s was not running after 5 minutes. Its state is %s.\n' "$name" "$state"
    stop
  fi
  dot
  sleep 1
done
while ! "$cli" ssh "$id" -- true </dev/null >/dev/null 2>"$err"; do
  if grep -q 'Permission denied (publickey)' "$err"; then
    [ "$n" -gt 0 ] && printf '\n'
    printf '%s refused the SSH login.\n' "$name"
    printf 'This machine has no SSH key registered with Homemade. To add one, run:\n\n'
    k=$HOME/.ssh
    [ -f "$k/id_ed25519.pub" ] || [ -f "$k/id_ecdsa.pub" ] || [ -f "$k/id_rsa.pub" ] || printf '  ssh-keygen -t ed25519\n'
    printf '  %s ssh-key add --label "%s"\n\n' "$show" "$host"
    printf '(add --file <path> to pick another key)\n\n'
    stop
  fi
  if late; then
    printf '\n%s did not answer for 5 minutes. The last try said:\n' "$name"
    cat "$err"
    stop
  fi
  dot
  sleep 2
done
rm -f "$err"
[ "$n" -gt 0 ] && printf '\n'
exec "$cli" ssh "$id"
]==]

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

local function is_file(p)
  local f = io.open(p)
  if f then f:close() return true end
  return false
end

-- palette rows are one line
local function short(s) return (tostring(s or ""):gsub("%s+", " ")) end

-- The name of the machine that runs this Rex server. On a Mac that is the
-- name in Sharing settings; elsewhere the short host name.
local function host_name()
  local tries = {}
  if is_file("/usr/sbin/scutil") then tries[#tries + 1] = { "/usr/sbin/scutil", "--get", "ComputerName" } end
  tries[#tries + 1] = { "/bin/hostname", "-s" }
  tries[#tries + 1] = { "/usr/bin/hostname", "-s" }
  for _, cmd in ipairs(tries) do
    if is_file(cmd[1]) then
      local ok, r = pcall(rex.exec, cmd, { timeout = 5 })
      local s = ok and r and r.ok and trim(r.stdout or "") or ""
      if s ~= "" then return s end
    end
  end
  return "this machine"
end

-- "Tunç's MBP" -> "tun_s_mbp": action names keep to a-z, 0-9 and _.
local function slug(s)
  local out = s:lower():gsub("[^a-z0-9]+", "_"):gsub("^_+", ""):gsub("_+$", "")
  return out ~= "" and out or "host"
end

function M.setup(opts)
  opts = opts or {}
  local cfg = {}
  for k, v in pairs(M.defaults) do cfg[k] = v end
  for k, v in pairs(opts) do if k ~= "keys" then cfg[k] = v end end
  local keys = {}
  for name, key in pairs(M.defaults.keys) do
    keys[name] = key
    if opts.keys and opts.keys[name] ~= nil then keys[name] = opts.keys[name] end
  end
  local CAT = cfg.category
  local LABEL = cfg.label or host_name()
  local PREFIX = cfg.names == "plain" and "homemade_" or ("homemade_" .. slug(LABEL) .. "_")
  local TITLE = "Homemade (" .. LABEL .. "): "

  local bin_cache
  local function bin()
    if bin_cache and is_file(bin_cache) then return bin_cache end
    local cli = cfg.cli
    if cli:find("/") then
      if is_file(cli) then bin_cache = cli return cli end
      error(("Homemade: no CLI at %s. Fix setup{ cli = ... } in your Rex config."):format(cli), 0)
    end
    for _, dir in ipairs(DIRS) do
      if is_file(dir .. "/" .. cli) then bin_cache = dir .. "/" .. cli return bin_cache end
    end
    local r = rex.exec({ "/usr/bin/which", cli })
    if r and r.ok and trim(r.stdout) ~= "" then bin_cache = trim(r.stdout) return bin_cache end
    error(("Homemade: can't find the %s command. Install it from homemade.dev, "
      .. "or set setup{ cli = \"/full/path/to/%s\" }."):format(cli, cli), 0)
  end

  local function argv(args)
    local a = { bin() }
    for _, x in ipairs(args) do a[#a + 1] = x end
    a[#a + 1] = "--json"
    a[#a + 1] = "--no-input"
    return a
  end

  -- Turn a failed run into one sentence for the person.
  local function why(r, err)
    if not r then return "Homemade: the CLI didn't start: " .. tostring(err) end
    if r.timed_out then return "Homemade: the CLI took too long to answer. Try again." end
    for _, out in ipairs({ r.stdout, r.stderr }) do
      local j = out and out:match("^%s*{") and rex.json.decode(out)
      if type(j) == "table" and type(j.error) == "table" then
        if j.error.code == "not_signed_in" then
          return ("Homemade: you're not signed in. On your Mac, run: %s login"):format(cfg.cli)
        end
        local msg = "Homemade: " .. tostring(j.error.message or j.error.code)
        if j.error.hint then msg = msg .. " (" .. j.error.hint .. ")" end
        return msg
      end
    end
    local text = trim((r.stderr ~= "" and r.stderr) or r.stdout or "")
    return "Homemade: the CLI failed" .. (text ~= "" and (": " .. short(text)) or ".")
  end

  local function decode(r)
    local j = rex.json.decode(r.stdout ~= "" and r.stdout or "{}")
    return type(j) == "table" and j or {}
  end

  -- Run one CLI command and return its JSON answer, or raise a clear error.
  local function hm(args, timeout)
    local r, err = rex.exec(argv(args), { timeout = timeout or 60 })
    if not r or not r.ok then error(why(r, err), 0) end
    return decode(r)
  end

  -- Run several CLI commands at once. Returns one answer per command (nil if
  -- that one failed) and the first error seen.
  local function hm_all(list)
    local handles, out, first_err = {}, {}, nil
    for i, args in ipairs(list) do
      handles[i] = { rex.exec.start(argv(args), { timeout = 60 }) }
    end
    for i = 1, #list do
      local h, err = handles[i][1], handles[i][2]
      local r = h and h:wait(65)
      if r and r.ok then
        out[i] = decode(r)
      else
        first_err = first_err or why(r, err or "timeout")
      end
    end
    return out, first_err
  end

  local function orgs()
    if cfg.orgs then return cfg.orgs end
    local list = hm({ "org", "list" })
    local slugs = {}
    for _, o in ipairs(list) do slugs[#slugs + 1] = { slug = o.slug, id = o.id, name = o.name } end
    return slugs
  end

  local function org_slug(o) return type(o) == "table" and o.slug or o end

  -- Every project in every team: { org = slug, id, name, slug }.
  local function projects()
    local os_ = orgs()
    local cmds = {}
    for i, o in ipairs(os_) do cmds[i] = { "project", "list", "--org", org_slug(o) } end
    local res, err = hm_all(cmds)
    local all = {}
    for i, o in ipairs(os_) do
      for _, p in ipairs(res[i] and res[i].projects or {}) do
        if p.status == nil or p.status == "active" then
          all[#all + 1] = { org = org_slug(o), id = p.id, name = p.name, slug = p.slug }
        end
      end
    end
    if #all == 0 and err then error(err, 0) end
    return all
  end

  -- Every VM and sandbox in every team, running ones first.
  -- The CLI's plain "vm list" only shows the project picked with "homemade use",
  -- so this asks once per project.
  local function machines(with_sandboxes)
    local os_ = orgs()
    local ps = projects()
    local cmds = {}
    for _, p in ipairs(ps) do cmds[#cmds + 1] = { "vm", "list", "--org", p.org, "--project-id", p.id } end
    local nvm = #cmds
    if with_sandboxes then
      for _, o in ipairs(os_) do cmds[#cmds + 1] = { "sandbox", "list", "--org", org_slug(o) } end
    end
    local res, err = hm_all(cmds)
    local seen, all = {}, {}
    for i = 1, #cmds do
      local list = i <= nvm and (res[i] and res[i].vms) or (res[i] and res[i].sandboxes) or {}
      for _, v in ipairs(list) do
        if not seen[v.id] and v.state ~= "stopped" then
          seen[v.id] = true
          local sandbox = i > nvm
          all[#all + 1] = {
            id = v.id,
            sandbox = sandbox,
            state = v.state or "unknown",
            name = sandbox and ("sandbox " .. v.id) or (v.name or v.slug or v.id),
            where = sandbox and (cmds[i][4] .. " · " .. (v.projectName or "base image"))
              or ((v.orgSlug or "") .. "/" .. (v.projectSlug or v.projectName or "")),
            active = v.lastActiveAt or v.createdAt or "",
          }
        end
      end
    end
    if #all == 0 and err then error(err, 0) end
    table.sort(all, function(a, b)
      local ra, rb = a.state == "running", b.state == "running"
      if ra ~= rb then return ra end
      return a.active > b.active
    end)
    return all
  end

  local function asleep(state) return state == "asleep" or state == "deep_asleep" or state == "sleeping" end

  local function pick_machine(title, list, empty)
    if #list == 0 then error("Homemade: " .. empty, 0) end
    local items = {}
    for i, m in ipairs(list) do
      if i > 2000 then break end
      items[#items + 1] = {
        id = m.id,
        title = m.name,
        subtitle = m.where,
        detail = m.state,
        icon = m.sandbox and "package" or "server",
      }
    end
    local id, reason = rex.ui.pick{ title = title, placeholder = "Filter by name or project", items = items }
    if id == nil then
      if reason == "cancelled" or reason == nil then return nil end
      error("Homemade: the list could not be shown (" .. tostring(reason) .. ").", 0)
    end
    for _, m in ipairs(list) do if m.id == id then return m end end
  end

  -- A VM named on the command line: look it up so we know its name and state.
  local function lookup(id)
    local r = rex.exec(argv({ "vm", "get", id }), { timeout = 30 })
    if r and r.ok then
      local v = decode(r).vm or {}
      return { id = id, name = v.name or v.slug or id, state = v.state or "unknown" }
    end
    local s = rex.exec(argv({ "sandbox", "get", id }), { timeout = 30 })
    if s and s.ok then
      local v = decode(s)
      v = v.sandbox or v
      return { id = id, name = "sandbox " .. id, state = v.state or "unknown", sandbox = true }
    end
    error(why(r), 0)
  end

  -- Open a tab (or split) on this Mac that waits for the VM, then SSHes in.
  -- From a phone's session list there is no session yet, so then it makes a
  -- new session named after the VM.
  local function open_terminal(ctx, m)
    if ctx.server then
      error("Homemade: open a session on the Mac that runs the plugin, then try again. "
        .. "This session lives on another server, which has no Homemade CLI.", 0)
    end
    local block = {
      flavor = TERMINAL,
      label = m.name,
      options = { shell = "none", command = { "/bin/sh", "-c", OPEN_SCRIPT, "homemade-open", bin(), m.id, m.name, cfg.cli, LABEL } },
    }
    local layout = { block = block }
    local r, err
    if not ctx.session_id then
      local s
      s, err = rex.call("session.create", {
        label = m.name,
        initial_windows = { { window_label = m.name, layout = layout } },
      })
      if s then
        local w = s.initial_windows and s.initial_windows[1] or {}
        r = { session_id = s.session_id, window_id = w.window_id, block_ids = w.block_ids }
      end
    elseif cfg.open_in == "split" and ctx.block_id then
      r, err = rex.session.new_split{
        session_id = ctx.session_id, anchor_id = ctx.block_id,
        direction = "horizontal", side = "after", focus = true, layout = layout,
      }
    else
      r, err = rex.session.new_window{ session_id = ctx.session_id, window_label = m.name, layout = layout }
    end
    if err or not r then error("Homemade: couldn't open a tab: " .. tostring(err), 0) end
    r.session_id = r.session_id or ctx.session_id
    return r
  end

  local function wake(m)
    if not m.sandbox and asleep(m.state) then hm({ "vm", "wake", m.id }) end
  end

  rex.action{
    name = PREFIX .. "open",
    title = TITLE .. "Open a VM",
    description = "Pick a VM or sandbox, wake it if it sleeps, and open an SSH session to it.",
    category = CAT,
    keywords = "ssh vm sandbox connect terminal",
    args = { vm = "string?" },
    run = function(ctx, args)
      local m = args.vm and lookup(args.vm)
        or pick_machine("Open a VM", machines(true), "you have no VMs yet. Create one with the New VM action.")
      if not m then return end
      wake(m)
      local r = open_terminal(ctx, m)
      return { vm = m.id, session_id = r.session_id, window_id = r.window_id, block_ids = r.block_ids }
    end,
  }

  rex.action{
    name = PREFIX .. "wake",
    title = TITLE .. "Wake a VM",
    description = "Wake a sleeping VM and wait until it runs.",
    category = CAT,
    keywords = "start resume",
    args = { vm = "string?" },
    run = function(ctx, args)
      local m = args.vm and lookup(args.vm)
      if not m then
        local list = {}
        for _, x in ipairs(machines(false)) do if asleep(x.state) then list[#list + 1] = x end end
        m = pick_machine("Wake a VM", list, "no VM is asleep.")
      end
      if not m then return end
      hm({ "vm", "wake", m.id })
      -- The wake call answers at once; wait up to 2 minutes for "running".
      local state = m.state
      for _ = 1, 60 do
        local r = rex.exec(argv({ "vm", "get", m.id }), { timeout = 20 })
        state = r and r.ok and (decode(r).vm or {}).state or state
        if state == "running" then break end
        rex.exec({ "/bin/sleep", "2" })
      end
      return { vm = m.id, name = m.name, state = state }
    end,
  }

  rex.action{
    name = PREFIX .. "sleep",
    title = TITLE .. "Sleep a VM",
    description = "Put a running VM to sleep. It keeps its memory and disk.",
    category = CAT,
    keywords = "stop pause suspend",
    args = { vm = "string?" },
    run = function(ctx, args)
      local m = args.vm and lookup(args.vm)
      if not m then
        local list = {}
        for _, x in ipairs(machines(false)) do if x.state == "running" then list[#list + 1] = x end end
        m = pick_machine("Sleep a VM", list, "no VM is running.")
      end
      if not m then return end
      if m.sandbox then error("Homemade: sandboxes never sleep.", 0) end
      hm({ "vm", "sleep", m.id })
      return { vm = m.id, name = m.name, state = "asleep" }
    end,
  }

  rex.action{
    name = PREFIX .. "new_vm",
    title = TITLE .. "New VM",
    description = "Create a VM from one of your projects and open it.",
    category = CAT,
    keywords = "create",
    args = { project = "string?", org = "string?" },
    run = function(ctx, args)
      local p
      if args.project then
        p = { id = args.project, org = args.org }
      else
        local ps = projects()
        if #ps == 0 then error("Homemade: you have no projects yet. Add one on homemade.dev.", 0) end
        local items = {}
        for _, x in ipairs(ps) do
          items[#items + 1] = { id = x.id, title = x.name, subtitle = x.org, icon = "folder" }
        end
        local id = rex.ui.pick{ title = "New VM from", placeholder = "Filter projects", items = items }
        if id == nil then return end
        for _, x in ipairs(ps) do if x.id == id then p = x end end
      end
      local cmd = { "vm", "create", "--project-id", p.id }
      if p.org then cmd[#cmd + 1] = "--org"; cmd[#cmd + 1] = p.org end
      local v = hm(cmd, 120).vm or {}
      if not v.id then error("Homemade: the VM was created but the CLI gave no id.", 0) end
      local r = open_terminal(ctx, { id = v.id, name = v.name or v.slug or v.id, state = v.state })
      return { vm = v.id, name = v.name, session_id = r.session_id, window_id = r.window_id, block_ids = r.block_ids }
    end,
  }

  rex.action{
    name = PREFIX .. "new_sandbox",
    title = TITLE .. "New Sandbox",
    description = "Create a throwaway sandbox (deleted after an hour) and open it.",
    category = CAT,
    keywords = "create throwaway",
    args = { org = "string?" },
    run = function(ctx, args)
      local org_id = args.org
      if not org_id then
        local os_ = orgs()
        if #os_ == 1 and type(os_[1]) == "table" then
          org_id = os_[1].id
        elseif #os_ > 1 then
          local items = {}
          for _, o in ipairs(os_) do
            if type(o) == "table" then
              items[#items + 1] = { id = o.id, title = o.name or o.slug, subtitle = o.slug, icon = "person" }
            else
              items[#items + 1] = { id = o, title = o, icon = "person" }
            end
          end
          org_id = rex.ui.pick{ title = "New sandbox in", placeholder = "Filter teams", items = items }
          if org_id == nil then return end
        end
      end
      local cmd = { "sandbox", "create" }
      if org_id then cmd[#cmd + 1] = "--org-id"; cmd[#cmd + 1] = org_id end
      local s = hm(cmd, 120)
      s = s.sandbox or s
      if not s.id then error("Homemade: the sandbox was created but the CLI gave no id.", 0) end
      local r = open_terminal(ctx, { id = s.id, name = "sandbox " .. s.id, sandbox = true, state = s.state })
      return { sandbox = s.id, session_id = r.session_id, window_id = r.window_id, block_ids = r.block_ids }
    end,
  }

  rex.action{
    name = PREFIX .. "link",
    title = TITLE .. "Add a VM to Rex",
    description = "Save a VM to Rex's hosts on this Mac (homemade link rex) and show the address to add in the Rex app.",
    category = CAT,
    keywords = "host link",
    args = { vm = "string?" },
    run = function(ctx, args)
      local m = args.vm and lookup(args.vm)
        or pick_machine("Add a VM to Rex", machines(false), "you have no VMs yet.")
      if not m then return end
      local j = hm({ "link", "rex", m.id }, 60)
      -- link saves the VM to the Rex server's host list. The Rex app keeps its own list, which
      -- only its Add Remote Host… button fills, so show the address to paste there.
      if j.address then
        rex.ui.input{
          title = "Now add it in the Rex app: click Add Remote Host… (the globe button at the bottom of the sidebar) and paste this address",
          value = j.address,
          confirm = "Done",
        }
      end
      return { vm = m.id, name = m.name, address = j.address, next = j.next }
    end,
  }

  for name, key in pairs(keys) do
    if key then rex.bind(key, PREFIX .. name) end
  end
end

return M
