# Viewer updates

Sensorium checks this project's signed release page when it opens and every six hours, while Check for Updates Automatically is on (the default). A newer version downloads quietly. Your Machines then shows one line beneath the list: `Sensorium <version> is ready.` with Restart Now. During a session Restart Now is hidden and the line adds that the update installs the next time Sensorium quits. Check for Updates… checks at once, even with automatic checks off.

## Sub-features

- `update-ready` a downloaded update, with Restart Now when no session runs.
- `update-ready-in-session` the line during a session: no button, and it says the update installs at quit.
- `update-checking` `Checking for updates…` after Check for Updates….
- `update-up-to-date` `Sensorium <version> is up to date.` after a manual check that found nothing newer, until the window is shown again.
- `update-failed` `Sensorium could not update: <reason>. It keeps running <version>.`
- `update-not-updatable` a copy that cannot replace itself, such as one opened from Downloads, says to move it to Applications.
- `update-setting` Check for Updates Automatically, a checkmark item in the Sensorium menu; off means no request until Check for Updates… is chosen.

## How to get to it (user POV)

- Open Sensorium; the line appears under the list in Your Machines when there is something to say.
- Sensorium menu: Check for Updates…, and Check for Updates Automatically.

## Driving it with verify-sensorium

Preconditions:

- Baseline from `README.md`.
- No network: renders and unit runners only. The runners serve a fake release page inside the process.

- **Update line.** Run `.claude/skills/verify-sensorium/scripts/render.sh updates viewer-update-1-ready.png viewer-update-2-ready-in-session.png viewer-update-3-checking.png viewer-update-4-up-to-date.png viewer-update-5-failed.png viewer-update-6-not-updatable.png`. All `ok:`. Each shows Your Machines with two machines and the line beneath Add a Machine; the running version is 0.4.0.
- **Ready, then in a session.** Read `viewer-update-1-ready.png` (`Sensorium 0.5.0 is ready.` and Restart Now) then `viewer-update-2-ready-in-session.png` (`It installs the next time Sensorium quits.` and no button).
- **Manual check.** Choose Check for Updates…. Read `viewer-update-3-checking.png` (`Checking for updates…`) then `viewer-update-4-up-to-date.png` (`Sensorium 0.4.0 is up to date.`).
- **Failure.** Read `viewer-update-5-failed.png`. `Sensorium could not update: the download did not match the release. It keeps running 0.4.0.`
- **Cannot update here.** Read `viewer-update-6-not-updatable.png`. `Move Sensorium to Applications and open it again to receive updates.`
- **Logic.** Run `./Scripts/run-unit-tests.sh` (unsandboxed). No `FAIL`. `SensoriumUpdateTestRunner` covers the manifest signature, download size and digest, install at quit with swap back, the handoff, the six-hour schedule, and refusing a copy that cannot update. The Client runner's `ViewerUpdateTests`, `YourMachinesWindowTests` and the menu parity tests cover the line, Restart Now, install at quit, and the menu items.

## Gotchas

- A copy is refused only when it runs from a translocated path or a folder the user cannot write to. Any writable folder can update; do not describe the rule as "outside /Applications".
- Automatic checks, downloads, and a manual check that cannot reach the release page show no line at all. An empty line is not a failure.
- A build with no release version or no readable signature has no updater: no line, no menu items. A development build may be one. The renders draw the line directly and are not affected.
- The menu items, a failed Restart Now, and Restart Now while it hands over have no render. Do not claim one was looked at.
- A real check, download, swap and Restart Now are proven only by a release install on a real machine, never by this skill. That makes network calls and needs the owner's approval.
- The host's update line is in `host-setup-window.md`. The host installs by itself whenever idle; the viewer waits for Restart Now or quit.
