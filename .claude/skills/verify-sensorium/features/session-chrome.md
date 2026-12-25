# Session chrome

Everything the viewer draws on its own screen over a live session: the status overlay after a drop, while reconnecting, when it gives up, or when the host stops the session; the stream HUD with decode path, scale and what limits fidelity; the shortcut strip that sends system shortcuts to the host and confirms disruptive ones; and short banners when a display request is refused.

## Sub-features

- `chrome-status` connecting, connecting after a failure, lost, reconnecting, gave up, unverified host, stopped at the host.
- `chrome-hud` healthy, held below the asked scale, old host, no readings, stale, software decoder, pointer captured, clamped choice, fidelity limited by link or by encoder.
- `chrome-hud-layering` the HUD over the canvas, and under the status panel when the session is lost.
- `chrome-shortcuts` the tab alone, opened, pinned, confirming Lock Screen.
- `chrome-notices` refusal banners: host screen active, over the host's limit, creation in progress, change failed, unknown reason.

## How to get to it (user POV)

- Connect to a machine from Your Machines. The session window opens at the first picture; the status overlay appears over it when the session drops.
- View menu, Session Diagnostics, for the HUD.
- Hover the small tab at the top centre of the session window for the shortcut strip.
- Displays or Resolution menu, a choice the host cannot honour, for a banner.

## Driving it with verify-sensorium

Preconditions:

- Baseline from `README.md`.

- **Connecting.** Pick a machine. Run `.claude/skills/verify-sensorium/scripts/render.sh chrome viewer-status-1-connecting-natural.png viewer-status-1b-connecting-after-failure-natural.png viewer-status-2-lost-natural.png viewer-status-3-reconnecting-natural.png viewer-status-4-gave-up-natural.png viewer-status-15-unverified-host-natural.png viewer-status-18-stopped-by-host-natural.png viewer-hud-1-healthy.png viewer-hud-2-held-below.png viewer-hud-3-old-host.png viewer-hud-4-stale.png viewer-hud-5-software-decoder.png viewer-hud-6-over-canvas.png viewer-hud-7-under-session-panel.png viewer-hud-8-pointer-captured.png viewer-hud-9-fixed-choice-clamped.png viewer-hud-10-fidelity-limited.png viewer-hud-11-fidelity-limited-by-encoder.png viewer-hud-14-no-readings.png viewer-shortcuts-0-handle.png viewer-shortcuts-1-shown.png viewer-shortcuts-1b-pinned.png viewer-shortcuts-2-confirming-lock.png viewer-notice-1-host-screen-active.png viewer-notice-2-exceeds-host-limit.png viewer-notice-3-creation-in-progress.png viewer-notice-4-change-failed.png viewer-notice-5-unrecognised-reason.png`. All `ok:`. `viewer-status-1-...` reads "Connecting to Workstation…" (the renderer names its machine "Workstation").
- **Drop and recover.** Read `viewer-status-2-lost-...`, `-3-reconnecting-...`, `-4-gave-up-...` in order. The last frame stays underneath; the headline moves from *Connection to Workstation lost.* to *Reconnecting to Workstation…* to *Cannot reach Workstation.*
- **Stopped at the host.** Read `viewer-status-18-stopped-by-host-natural.png`. `SESSION ENDED`, `Stopped at Workstation.`, with Quit Sensorium, Your Machines and Try Again. That nothing redials by itself is proven by `ViewerHostStopTests`.
- **Unverified host.** Read `viewer-status-15-unverified-host-natural.png`. `Could not connect to Workstation.` explains the key did not match the one saved at pairing; the only buttons are Quit Sensorium, Your Machines and Pair Again, with no way to connect anyway.
- **HUD.** Choose View, Session Diagnostics. Read `viewer-hud-1-healthy.png`, `-5-software-decoder.png` (DECODER `software`), `-10-fidelity-limited.png` (LIMITED BY `the link`), `-11-fidelity-limited-by-encoder.png` (`Workstation's encoder`), and `-14-no-readings.png`. Each names the decode path and what limits the picture. With no readings, the note names the host that has sent no measurements. `-2-`, `-3-`, `-4-`, `-8-` and `-9-` cover a scale held below the one asked for, an older host, a stale reading, a captured pointer and a clamped fixed choice.
- **Layering.** Read `viewer-hud-6-over-canvas.png` and `-7-under-session-panel.png`. The status panel and its buttons sit above the HUD.
- **Shortcut strip.** Hover the tab, open, pin, press Lock Screen. Read `viewer-shortcuts-0-...` through `-2-...` in order. The last replaces the row with one confirmation question.
- **Banners.** Read `viewer-notice-1-...` through `-5-...`. Each starts `Could not add a private desktop:` or `Could not add another private desktop:`, sized to fit; some run to two sentences.
- **Live chrome (opt-in).** No smoke drives the overlays on a window. The HUD, strip and overlay logic is covered by `./Scripts/run-unit-tests.sh` (unsandboxed, no `FAIL`): `SessionHUDRowLayoutTests`, `ShortcutStripTests`, `SessionChromeLayoutTests`, `ViewerHostStopTests`.

## Gotchas

- Files with `-natural` sit over a synthetic frame; `-stream1.0x`/`-stream1.5x` versions exist for canvas content only. Viewer-local chrome never crosses the wire, so cite the single-pass file.
- The connecting overlay is opaque, so its stream passes are identical to the natural one by design. No window shows it: a first dial is reported on the machine's row in Your Machines, and the session window opens at the first picture.
- Menus (View, Resolution, Displays, Screen) have no render. Do not claim one was looked at.
- "private desktop" is the product's only name for a session-owned display; "virtual display" and "canvas" must never appear in a PNG. Seeing either is a defect.
