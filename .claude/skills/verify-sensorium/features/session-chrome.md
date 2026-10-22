# Session chrome

Everything the viewer draws on its own screen over a live session: the status overlay after a drop, while reconnecting, when it gives up, or when the host stops the session; the stream HUD with decode path, scale and what limits fidelity; the shortcut strip that sends system shortcuts to the host and confirms disruptive ones; and short banners when a display request is refused.

## Sub-features

- `chrome-status` lost, reconnecting, gave up, unverified host, stopped at the host. Connecting and connecting-after-failure are rendered but never reach the screen on macOS (see Gotchas).
- `chrome-hud` healthy, held below the asked scale, old host, stale, software decoder, pointer captured, clamped choice, fidelity limited by link or by encoder.
- `chrome-hud-layering` the HUD over the canvas, and under the status panel when the session is lost.
- `chrome-shortcuts` handle only, opened, pinned, confirming Lock Screen (Quit App asks the same way).
- `chrome-notices` refusal banners from the Displays menu: host screen active, over the host's limit, creation in progress, change failed, unknown reason. The same banner carries refused Screen > Resolution changes and refused clipboard copies; those have no render.

## How to get to it (user POV)

- Connect to a machine from Your Machines. The session window appears at the first picture; until then, and for any failure before it, the Your Machines row shows the state. The status overlay appears only after a session has been live.
- View menu, Session Diagnostics, for the HUD.
- Hover the handle at the top centre of the session window, or press Command-Control-Shift-Space, for the shortcut strip. Escape closes it.
- Displays menu, or Screen > Resolution, a choice the host cannot honour, for a banner. The top-level Resolution menu shows a held-back choice as a disabled item and in the HUD, never as a banner.

## Driving it with verify-sensorium

Preconditions:

- Baseline from `README.md`.

- **Connecting.** Pick a machine. Run `.claude/skills/verify-sensorium/scripts/render.sh chrome viewer-status-1-connecting-natural.png viewer-status-1b-connecting-after-failure-natural.png viewer-status-2-lost-natural.png viewer-status-3-reconnecting-natural.png viewer-status-4-gave-up-natural.png viewer-status-15-unverified-host-natural.png viewer-hud-1-healthy.png viewer-hud-2-held-below.png viewer-hud-3-old-host.png viewer-hud-4-stale.png viewer-hud-5-software-decoder.png viewer-hud-6-over-canvas.png viewer-hud-7-under-session-panel.png viewer-hud-8-pointer-captured.png viewer-hud-9-fixed-choice-clamped.png viewer-hud-10-fidelity-limited.png viewer-hud-11-fidelity-limited-by-encoder.png viewer-shortcuts-0-handle.png viewer-shortcuts-1-shown.png viewer-shortcuts-1b-pinned.png viewer-shortcuts-2-confirming-lock.png viewer-notice-1-host-screen-active.png viewer-notice-2-exceeds-host-limit.png viewer-notice-3-creation-in-progress.png viewer-notice-4-change-failed.png viewer-notice-5-unrecognised-reason.png`. All `ok:`. Status and banner renders name the machine "workstation"; HUD and strip renders say "Workstation".
- **Drop and recover.** Read `viewer-status-2-lost-...`, `-3-reconnecting-...`, `-4-gave-up-...` in order. The last frame stays underneath; the words move from lost to reconnecting to cannot reach.
- **Stopped at the host.** No render and no loopback step. Run `./Scripts/run-unit-tests.sh` (unsandboxed); `ViewerHostStopTests` must pass, including `a session a person at the host stopped says so in the window, over the dimmed picture it left`. The window reads `SESSION ENDED`, `Stopped at <host>.`, with Quit Sensorium, Your Machines and Try Again, and nothing redials by itself.
- **Unverified host.** Read `viewer-status-15-unverified-host-natural.png`. `Could not connect to workstation.` explains the key did not match the one saved at pairing; the only buttons are Quit Sensorium, Your Machines and Pair Again, with no way to connect anyway. On screen this panel follows a session that was live; a key mismatch on the first connect shows on the Your Machines row instead.
- **HUD.** Choose View, Session Diagnostics. Read `viewer-hud-1-healthy.png`, `-5-software-decoder.png` (DECODER `software`), `-10-fidelity-limited.png` (LIMITED BY `the link`) and `-11-fidelity-limited-by-encoder.png` (`Workstation's encoder`). Each names the decode path and what limits the picture. `-2-`, `-3-`, `-4-`, `-8-` and `-9-` cover a scale held below the one asked for, an older host, a stale reading, a captured pointer and a clamped fixed choice.
- **Layering.** Read `viewer-hud-6-over-canvas.png` and `-7-under-session-panel.png`. The status panel and its buttons sit above the HUD.
- **Shortcut strip.** Hover the handle, open, pin, press Lock Screen. Read `viewer-shortcuts-0-...` through `-2-...` in order. The last replaces the row with one confirmation question.
- **Banners.** Read `viewer-notice-1-...` through `-5-...`. Each starts `Could not add a second display: workstation …`, sized to fit; some run to two sentences.
- **Live chrome (opt-in).** No smoke drives the overlays on a window. The HUD, strip and overlay logic is covered by `./Scripts/run-unit-tests.sh` (unsandboxed, no `FAIL`): `SessionHUDRowLayoutTests`, `ShortcutStripTests`, `SessionChromeLayoutTests`, `ViewerHostStopTests`.

## Gotchas

- `viewer-status-*` overlays sit over a synthetic frame and come in `-natural`, `-stream1.0x` and `-stream1.5x` passes; only the frame underneath differs, so cite `-natural`. HUD, strip and banner renders have a single pass.
- The connecting overlay is opaque, so its stream passes are identical to the natural one by design.
- `viewer-status-1-connecting` and `-1b-` are constructed states. On macOS the session window is not on screen before the first picture, so no person sees them; do not cite them as what a user sees.
- Menus (View, Resolution, Displays, Screen) have no render. Do not claim one was looked at.
- The words "workstation" and "virtual display" are product copy; "canvas" must never appear in these renders. Seeing it is a defect. Live failure lines can say "session canvas" by design.
