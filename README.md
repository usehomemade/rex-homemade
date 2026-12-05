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

## Use

| Action | What it does |
| --- | --- |
| Homemade: Open a VM | Lists your VMs and sandboxes. Wakes the one you pick if it sleeps, then opens a tab running `homemade ssh <vm>`. |
| Homemade: Wake a VM | Lists the sleeping VMs, wakes the one you pick and waits until it runs. |
| Homemade: Sleep a VM | Lists the running VMs and puts the one you pick to sleep. It keeps its memory and disk. |
| Homemade: New VM | Lists your projects, creates a VM from the one you pick and opens it. |
| Homemade: New Sandbox | Creates a sandbox (deleted after an hour) and opens it. |
| Homemade: Add a VM to Rex | Runs `homemade link rex <vm>`, so the VM shows up in Rex's hosts on this Mac. |

The list covers every team you belong to, with running VMs at the top.

Scripts can skip the list by naming the VM:

```sh
rex do homemade_open vm=aw74je3fxfjbehpw
rex do homemade_sleep vm=aw74je3fxfjbehpw
```

## Configure

```lua
require("homemade").setup{
  cli = "homemade",      -- the CLI's name or full path
  open_in = "tab",       -- or "split", next to the pane you're in
  orgs = nil,            -- e.g. { "my-team" } to show only some teams
  category = "Homemade", -- the group name in the palette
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

## From your phone

Rex runs this file on the Mac that runs your Rex server. When the iPhone app is connected to that Mac and you're in one of its sessions, the Homemade actions show up in the phone's palette too. The Mac runs the CLI and the SSH session, and the phone shows the tab. Nothing needs to be installed on the phone. If you run an action from the session list, outside any session, the plugin opens a new session named after the VM.

## How it works

Every action runs the `homemade` CLI with `rex.exec`. The plugin holds no token and makes no network calls of its own. "Open a VM" starts a small `/bin/sh` loop in the new tab that tries `homemade ssh <vm> -- true` every 2 seconds, then hands the tab over to `homemade ssh <vm>`.

## Limits

- Your Mac has to be on, with Rex running. The phone can't reach a VM without it.
- Open a VM only works in a session on that Mac. A session on another Rex server has no Homemade CLI to run.
- Errors (not signed in, CLI missing, a VM that is gone) show up as the action's error message in Rex.
- The palette shows at most 2,000 VMs.
- New Sandbox and New VM pass no name, size or region. Use the CLI or the dashboard when you need those.

## Check

`test/check.sh` loads the plugin into a throwaway Rex config and checks that all six actions load. `test/smoke.lua` runs one action from a `rex do` script without the palette:

```sh
test/check.sh
rex do test/smoke.lua plugin=$PWD/homemade.lua action=list   # prints your VMs, changes nothing
```

## License

MIT
