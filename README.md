# rex-homemade

Open your [Homemade](https://homemade.dev) VMs from the [Rex](https://www.superlogical.com/rex) command palette. Pick a VM and you get an SSH session to it in a new tab. If the VM is asleep, the plugin wakes it and waits until it answers.

![The Rex command palette with "Homemade" typed in, listing the plugin's six actions](media/rex-command-palette.webp)

It works from Rex on your iPhone too, as long as your Mac is on and running Rex.

## Install

You need the `homemade` CLI on your Mac, signed in, with an SSH key registered:

```sh
brew install usehomemade/tap/homemade
homemade login
homemade ssh-key add --label "My computer"   # no key yet? run ssh-keygen -t ed25519 first
```

Then, in a Rex terminal:

```sh
mkdir -p ~/.config/rex
curl -fsSL -o ~/.config/rex/homemade.lua https://raw.githubusercontent.com/usehomemade/rex-homemade/main/homemade.lua
echo 'require("homemade").setup()' >> ~/.config/rex/init.lua
rex config reload
```

To update later, run the `curl` line again, then `rex config reload`.

## Use

Press Cmd+Shift+P and type "Homemade". Every title carries the name of the machine that runs the plugin, so on a Mac called MBP you see "Homemade (MBP): Open a VM".

| Action | What it does |
| --- | --- |
| Open a VM | Lists your VMs and sandboxes, running ones first. Opens the one you pick in a new tab, and wakes it if it sleeps. |
| Wake a VM | Lists the sleeping VMs and wakes the one you pick. |
| Sleep a VM | Lists the running VMs and puts the one you pick to sleep. Its memory and disk are kept. |
| New VM | Creates a VM from one of your projects and opens it. |
| New Sandbox | Creates a sandbox and opens it. The sandbox is deleted after an hour. |
| Add a VM to Rex | Runs `homemade link rex` for the VM you pick, then shows its `ssh://` address. |

The list covers every team you're in.

Here is a tab that "Open a VM" made, with an SSH session on a VM called hidden-shore:

![A Rex tab named hidden-shore with a shell prompt on the VM](media/rex-ssh-session.webp)

"Add a VM to Rex" is for running Rex sessions on the VM itself, so they survive your Mac going to sleep. On a Mac, `homemade link rex` also puts the VM in the Rex app's sidebar. Quit and reopen Rex to see it. If it isn't there, click Add Remote Host… (the globe at the bottom of the sidebar) and paste the address.

### From scripts

Name the VM and the action skips the list. Action names include your machine's name, so look yours up first:

```sh
rex actions | grep homemade
rex do homemade_mbp_open vm=abc123vmid
rex do homemade_mbp_sleep vm=abc123vmid
```

If your scripts run on several machines, set `names = "plain"`. The actions are then called `homemade_open`, `homemade_sleep` and so on everywhere.

## Configure

Every option, with its default:

```lua
require("homemade").setup{
  cli = "homemade",      -- the CLI's name or full path
  open_in = "tab",       -- or "split", next to the pane you're in
  orgs = nil,            -- { "my-team" } shows only that team
  category = "Homemade", -- the group name in the palette
  label = nil,           -- name in titles and action names; nil uses the machine's name
  names = "unique",      -- or "plain" for homemade_open, homemade_wake, ...
  keys = {               -- for example open = "cmd+shift+h"
    open = false,
    wake = false,
    sleep = false,
    new_vm = false,
    new_sandbox = false,
    link = false,
  },
}
```

The plugin binds no keys until you set them.

Rex's server on a Mac has a short PATH, so the plugin looks for the CLI in `~/.local/bin`, `/opt/homebrew/bin` and `/usr/local/bin` itself. If yours is somewhere else, put the full path in `cli`.

The default label is your Mac's name from Sharing settings, or `hostname -s` on Linux. Action names use it in lowercase with `_` for everything that isn't a letter or digit: "Work Mac" gives `homemade_work_mac_open`.

## On your phone

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="media/rex-iphone-to-vms.dark.svg">
  <img src="media/rex-iphone-to-vms.svg" alt="Rex on an iPhone connects over Tailscale to a Rex server, on a Mac or an always-on VM, and that server opens the VMs">
</picture>

You don't install anything on the phone. Connect the Rex iPhone app to your Mac, open one of the Mac's sessions, and the Homemade actions are in the phone's palette. Your Mac runs the CLI and holds the SSH connection; the phone shows the tab. Run an action from the session list instead, and the plugin opens a new session named after the VM.

The catch is that your Mac has to stay awake. When it sleeps, the actions disappear and the SSH sessions it opened end. The VMs keep running.

A phone can be connected to several Rex servers, and each one that runs this plugin shows its own actions, labeled with its name. Leave `names` at its default in that case: Rex hides actions when two servers use the same names.

### Without your Mac

Run the Rex server and this plugin on a Homemade VM that never sleeps. The [Rex page in our docs](https://docs.homemade.dev/rex#use-an-always-on-vm-as-your-rex-server) has the steps. That VM needs its own SSH key before your other VMs let it in:

```sh
ssh-keygen -t ed25519
homemade ssh-key add --label "$(hostname -s)"
```

`ssh-key add` picks up `id_ed25519.pub`, `id_ecdsa.pub` or `id_rsa.pub` from `~/.ssh`. Use `--file <path>` for any other key.

## What it runs on your machine

Every action runs the `homemade` CLI through `rex.exec`. The plugin stores no token and makes no network calls of its own.

"Open a VM" starts a small `/bin/sh` loop in the new tab. The loop asks `homemade vm get` once a second until the VM is running, because an SSH try before that keeps failing for about a minute. Then it tries SSH every 2 seconds and hands the tab over to `homemade ssh <vm>`. If the VM refuses your key, it stops and prints the command to add one. After 5 minutes it gives up and shows the last error.

## Limits

- "Open a VM" needs a session on the machine that runs the plugin. A session on another Rex server has no Homemade CLI to run.
- "New VM" and "New Sandbox" don't ask for a name, size or region. Use the CLI or the dashboard for those.
- The palette lists at most 2,000 VMs.

## Test

```sh
test/check.sh                                                # loads the plugin in a throwaway Rex config
rex do test/smoke.lua plugin=$PWD/homemade.lua action=list   # prints your VMs, changes nothing
```

## More

- [Rex in the Homemade docs](https://docs.homemade.dev/rex)
- [Rex terminal on a remote VM](https://homemade.dev/blog/rex-terminal-remote-vm), how we use this day to day

MIT license.
