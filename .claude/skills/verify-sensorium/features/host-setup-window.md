# Host setup window

Opening Sensorium Host shows its one window: whether this machine is reachable on the tailnet, what permission is missing and a button that opens it, who is connected with a Stop button, the setting checkboxes, the paired machines with each one's Share host screen switch, Rename and Remove, how the last host-screen session ended, and whether updates install. A menu-bar panel mirrors the live state.

## Sub-features

- `host-no-address` no tailnet address found: `Tailscale is not installed` with Download Tailscale, or `Tailscale is not running` with Open Tailscale.
- `host-ready` reachable, nobody connected, Show pairing code offered, with the setting checkboxes: Open at login, Install updates automatically (only in a build that can update itself), Offer a private desktop, Allow connections from this network.
- `host-permission` Screen Recording not granted, with a button that opens the permission.
- `host-connected` a connected viewer, virtual display or host screen, with Stop; a pairing code can be shown beside it, with Hide code.
- `host-paired-list` paired machines: empty, one with sharing off, two, named and unnamed, two displays with the same name, armed with no display list. Each row has Rename, Remove, a Share host screen switch and, when sharing is on, Ask me first if this machine is in use.
- `host-rename` Rename on a paired machine opens a sheet holding its current name.
- `host-last-session` the last host-screen session, clean stop or reconciled after a crash.
- `host-identity` the host cannot read its own key and offers Try again, then Make a new key, which asks to confirm.
- `host-menu-panel` the menu-bar panel: hosting, pairing, serving, permission missing.
- `host-updates` the update line under Install updates automatically: up to date, waiting for no machine to be connected, failed, a copy that cannot replace itself where it runs (it says to move it to Applications), automatic updates off.

## How to get to it (user POV)

- Double-click Sensorium Host.app on the host. The window opens itself.
- Click the Sensorium Host menu-bar item for the panel.

## Driving it with verify-sensorium

Preconditions:

- Baseline from `README.md`.

- **Window states.** Open the host. Run `.claude/skills/verify-sensorium/scripts/render.sh host-window host-window-1-no-address-found.png host-window-3-ready-no-machines-paired.png host-window-6-connected.png host-window-7-connected-host-screen.png host-window-8-screen-recording-not-granted.png host-window-9-paired-machines-none.png host-window-10-paired-machines-one-blocked.png host-window-11-paired-machines-two.png host-window-12-last-session-clean-stop.png host-window-13-last-session-not-clean.png host-window-14-no-address-tailscale-installed.png host-window-15-identity-needs-replacing.png host-window-17-paired-machines-named-and-unnamed.png host-window-18-paired-machines-same-name-displays.png host-window-19-paired-machines-armed-without-displays.png host-window-20-connected-with-pairing-code.png host-rename-sheet.png host-menu-panel-2-hosting.png host-menu-panel-3-pairing.png host-menu-panel-4-serving.png host-menu-panel-5-permission-missing.png host-window-21-update-up-to-date.png host-window-22-update-waiting.png host-window-23-update-failed.png host-window-24-update-not-updatable.png host-window-25-automatic-updates-off.png`. All `ok:`.
- **No address.** Read `host-window-1-no-address-found.png` (`Tailscale is not installed`, Download Tailscale) and `host-window-14-no-address-tailscale-installed.png` (`Tailscale is not running`, Open Tailscale).
- **Missing permission.** Read `host-window-8-screen-recording-not-granted.png`. `Screen Recording is not allowed` under a `SCREEN RECORDING NEEDED` eyebrow, and an `Open Screen Recording settings` button above Show pairing code.
- **Connected and stop.** Read `host-window-6-connected.png` and `host-window-7-connected-host-screen.png`. Each names the connected machine and shows Stop; the host-screen one is visibly distinct.
- **Paired machines.** Read `host-window-9-...` through `-11-...` and `-17-...` through `-19-...`. `-10-` shows one row with Rename, Remove and the Share host screen switch off, and no line under it; `-11-` adds Ask me first if this machine is in use and the display name; `-17-` shows a key line under a named row; same-named displays are told apart by position. A reason line (such as `No display on this machine can be shared right now.`) appears only on an armed row whose displays cannot be shared, and has no render.
- **Code while connected.** Read `host-window-20-connected-with-pairing-code.png`. Stop, six digits and Hide code are all on screen.
- **Key unreadable.** Read `host-window-15-identity-needs-replacing.png`. `Sensorium Host cannot read its own key`, Try again above Make a new key.
- **Updates.** Read `host-window-21-...` through `-25-...`. Each shows Install updates automatically with its line: up to date; will install when no machine is connected; could not update, still running the old version; move Sensorium Host to Applications. In `-25-` the box is unchecked.
- **Rename.** Choose Rename on the first paired machine. Compare `host-window-11-paired-machines-two.png` with `host-rename-sheet.png`. The sheet's field holds that machine's current name.
- **Rename and settings logic.** Run `./Scripts/run-unit-tests.sh` (unsandboxed). No `FAIL`; `PairedMachineRenameTests`, `PairedMachinesSharingToggleTests`, `HostPrivateDesktopSettingTests` and `HostLocalNetworkSettingTests` cover what each control stores.
- **Menu-bar panel.** Read `host-menu-panel-2-...` through `-5-...`. The serving panel names the connected machine; the permission panel names what was revoked.

## Gotchas

- `host-window-2` and `-16` do not exist; numbering has gaps. Use the names in `index.txt`.
- These are renders. The live window on the owner's host is never opened, clicked, or quit for verification.
- The setting checkboxes render in every state. Renders 1 to 20 come from a build with no updater, so they show three; the installed host shows Install updates automatically as a fourth. What checking them stores is proven only by the Host runner.
- No render covers the Accessibility permission alert, CAPTURE STOPPED, the Open at login approval and unavailable lines, or the menu-bar menu items. Do not claim one was looked at.
- The window is 360 pt wide at its content height; a clipped row in the PNG is a real layout defect.
