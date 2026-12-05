# rex-homemade

Open your [Homemade](https://homemade.dev) VMs from the [Rex](https://www.superlogical.com/rex) command palette. Pick a VM and you get an SSH session to it in a new tab. If the VM is asleep, the plugin wakes it first and waits until it answers.

It also works from the Rex iPhone app, as long as your Mac is on and Rex is running there.

## Install

You need the `homemade` CLI on your Mac, signed in (`homemade login`).

```sh
curl -o ~/.config/rex/homemade.lua https://raw.githubusercontent.com/usehomemade/rex-homemade/main/homemade.lua
echo 'require("homemade").setup()' >> ~/.config/rex/init.lua
rex config reload
```

Open the command palette and type "Homemade".

You also need an SSH key registered with Homemade on the machine that runs the plugin (`homemade ssh-key add`). Without one, Open a VM stops and shows the command to add it.

## Use

Each title starts with "Homemade (<label>)", where the label is the name of the machine that runs the plugin, for example "Homemade (MBP): Open a VM".

| Action | What it does |
| --- | --- |
| Homemade: Open a VM | Lists your VMs and sandboxes. Wakes the one you pick if it sleeps, then opens a tab running `homemade ssh <vm>`. |
| Homemade: Wake a VM | Lists the sleeping VMs, wakes the one you pick and waits until it runs. |
| Homemade: Sleep a VM | Lists the running VMs and puts the one you pick to sleep. It keeps its memory and disk. |
| Homemade: New VM | Lists your projects, creates a VM from the one you pick and opens it. |
| Homemade: New Sandbox | Creates a sandbox (deleted after an hour) and opens it. |
| Homemade: Add a VM to Rex | Runs `homemade link rex <vm>`, which saves the VM to Rex's hosts on this Mac (for `rex -S`), then shows the VM's `ssh://` address. The Rex app keeps its own list of hosts, so add that address there with Add Remote Host… (the globe button at the bottom of the sidebar). |

The list covers every team you belong to, with running VMs at the top.

Scripts can skip the list by naming the VM. Action names include the label, so look yours up first:

```sh
rex actions | grep homemade
rex do homemade_mbp_open vm=abc123vmid
rex do homemade_mbp_sleep vm=abc123vmid
```

Set `names = "plain"` if your scripts should use the same names on every machine (`homemade_open`, `homemade_sleep` and so on).

## Configure

```lua
require("homemade").setup{
  cli = "homemade",      -- the CLI's name or full path
  open_in = "tab",       -- or "split", next to the pane you're in
  orgs = nil,            -- e.g. { "my-team" } to show only some teams
  category = "Homemade", -- the group name in the palette
  label = nil,           -- name in titles and action names; nil uses the host name
  names = "unique",      -- or "plain" for homemade_open, homemade_wake, ...
  keys = {               -- no keys are bound unless you set them
    open = "cmd+shift+h",
    wake = false,
    sleep = false,
    new_vm = false,
    new_sandbox = false,
    link = false,
  },
}
```

The Rex server on a Mac has a short PATH, so the plugin looks for the CLI in `~/.local/bin`, `/opt/homebrew/bin` and `/usr/local/bin` itself. If yours lives somewhere else, give the full path in `cli`.

The default label is the Mac's name from Sharing settings (`scutil --get ComputerName`), or `hostname -s` on Linux. Action names use it in lowercase, with every other character turned into `_`: "Work Mac" gives `homemade_work_mac_open`.

## From your phone

Rex runs this file on the Mac that runs your Rex server. When the iPhone app is connected to that Mac and you're in one of its sessions, the Homemade actions show up in the phone's palette too. The Mac runs the CLI and the SSH session, and the phone shows the tab. Nothing needs to be installed on the phone. If you run an action from the session list, outside any session, the plugin opens a new session named after the VM.

The phone can connect to several Rex servers at once. Each server that runs this plugin shows its own Homemade actions, labeled with its name, so you can tell which machine will run them. Rex hides actions when two servers use the same names, so leave `names` at its default when more than one server runs the plugin.

## A VM as an always-on Rex server

You can run the plugin on a Homemade VM instead of your Mac, so the phone works while the Mac is off. Install the CLI there, sign in, and register an SSH key for that VM:

```sh
ssh-keygen -t ed25519
homemade ssh-key add --label "$(hostname -s)"
```

`ssh-key add` uses `~/.ssh/id_ed25519.pub`, `id_ecdsa.pub` or `id_rsa.pub`. Add `--file <path>` to pick another key. Without a key, other VMs refuse its SSH login and Open a VM shows these commands.

## How it works

Every action runs the `homemade` CLI with `rex.exec`. The plugin holds no token and makes no network calls of its own. "Open a VM" starts a small `/bin/sh` loop in the new tab. It asks `homemade vm get` every second until the VM is running, because an SSH try before that fails for about a minute. Then it tries `homemade ssh <vm> -- true` every 2 seconds, then hands the tab over to `homemade ssh <vm>`. If a try says "Permission denied (publickey)", the loop stops and shows how to add a key. After 5 minutes it stops and shows the last error.

## Limits

- Your Mac has to be on, with Rex running. The phone can't reach a VM without it.
- Open a VM only works in a session on that Mac. A session on another Rex server has no Homemade CLI to run.
- Errors (not signed in, CLI missing, a VM that is gone) show up as the action's error message in Rex.
- The palette shows at most 2,000 VMs.
- New Sandbox and New VM pass no name, size or region. Use the CLI or the dashboard when you need those.

## Check

`test/check.sh` loads the plugin into a throwaway Rex config and checks that all six actions load, with the right names and titles for the default, a custom label and `names = "plain"`. `test/smoke.lua` runs one action from a `rex do` script without the palette:

```sh
test/check.sh
rex do test/smoke.lua plugin=$PWD/homemade.lua action=list   # prints your VMs, changes nothing
```

## License

MIT
