# Private desktop

When the person at the host turns on "Offer a private desktop" in Sensorium Host (off by default), a viewer can ask for a virtual display by name. The host creates a session-owned display that is not shown on its own screens, with a launcher listing the host's applications on the left and an editor on the right. Closing or losing the session removes the display. With the setting off, the host refuses and the viewer says how to turn it on.

## Sub-features

- `pd-setting` the host checkbox `Offer a private desktop`, saved at once; turning it off refuses the next request but leaves a live one running.
- `pd-ask` the viewer asks by name: Screen menu, Virtual Display; Screen, Start with, Virtual Display (saved for the next launch); Connect with a Virtual Display on a session-ended panel, or in a Your Machines row's menu after a failed host-screen attempt.
- `pd-launcher` the launcher: filter by name, arrows and Return to launch, Esc to close; a match, no match, nothing installed, launched, failed to launch, the field holding the keyboard.
- `pd-workspace` the whole display: launcher, editor text, and the hint `⌘L focuses the launcher · Esc returns to the editor`.
- `pd-not-offered` the host does not offer it: the viewer stops dialling, says `<host> does not offer a virtual display.` with how to turn it on, and hides every Virtual Display choice.
- `pd-teardown` a goodbye or a dropped connection removes the display.

## How to get to it (user POV)

- Host: Sensorium Host window, tick Offer a private desktop.
- Viewer, live session: Screen menu, Virtual Display. Or Connect with a Virtual Display on the panel after a host-screen session ends.

## Driving it with verify-sensorium

Preconditions:

- Baseline from `README.md`.
- For smokes: an approved opt-in integration test and doctor's `preconditions met`.

- **Launcher and workspace.** Run `.claude/skills/verify-sensorium/scripts/render.sh private-desktop host-launcher-1-populated-natural.png host-launcher-2-filtered-one-match-natural.png host-launcher-3-no-match-filter-natural.png host-launcher-4-empty-catalog-natural.png host-launcher-5-launch-succeeded-natural.png host-launcher-6-launch-failed-natural.png host-launcher-7-active-selection-natural.png host-workspace-content-natural.png`. All `ok:`.
- **Launcher states.** Read `host-launcher-1-...` (`Filter by name`, `APPLICATIONS`, a count of applications, the key hints), `-3-...` (`No Matching Applications`, `Clear the filter, or type fewer letters.`), `-4-...` (`Nothing to Launch`, `Install an application on Kestrel Studio and reconnect.`), `-5-...` (`<App> is open.` in green), `-6-...` (`<App> did not open on Kestrel Studio. It may no longer be installed there.` in red) and `-7-...` (accent selection and field border).
- **Workspace.** Read `host-workspace-content-natural.png`. `Your virtual display is ready. Launch an application from the list on the left; its window opens here. Closing the session removes this display.` and the ⌘L hint above it.
- **Offered at the viewer.** Read `viewer-status-5-ended-canvas-session-active-natural.png`. Connect with a Virtual Display beside Your Machines.
- **Setting, refusal and menus.** Run `./Scripts/run-unit-tests.sh` (unsandboxed). No `FAIL`. The Host runner's `HostPrivateDesktopSettingTests` covers the default, saving, refusal and switching off; the Client runner's `OfferedHostScreenStartTests` covers the hidden menu row, the panel button only when offered, and the refusal sentence; the Integration runner checks that a lost connection releases the display.
- **Live display (opt-in).** Run one of `Scripts/run-real-local-video-smoke.sh` (port 7782, `PASS: real local video smoke`), `run-real-local-workspace-input-smoke.sh` (7781), `run-real-local-resize-smoke.sh` (7787) or `run-real-local-focus-release-smoke.sh` (7788), then `.claude/skills/verify-sensorium/scripts/keep-smoke-evidence.sh <smoke> <label>`. `host.log` has `workspace started on session canvas` and `capture started on session canvas`; `display-inventory-pre.json` and `-post.json` match.

## Gotchas

- The launcher lists this machine's real applications. Renders stay under `Artifacts/verify/`; never copy an application name from them into a file in the repository.
- `host-launcher-2-filtered-one-match` exists only when some installed application name matches exactly one entry.
- No render shows the not-offered panel or sentence, and every `host-window-*` render draws the checkbox unticked. Only the unit runners prove them.
- The smokes start the host with its `serve` verb, which always offers the private desktop. They never prove the checkbox.
- The inventory comparison runs after the smoke stops its host, so it passes even if the display was removed only at shutdown. To prove removal at disconnect, find `session canvas released display` in the kept `host.log` before the host stopped.
- A stopped mid-session host can leave the display behind until logout. Let every smoke end on its own.
- The launcher reads the application list once per session; an application installed later appears after reconnecting.
