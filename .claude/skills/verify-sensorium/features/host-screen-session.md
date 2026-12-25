# Host screen session

A paired, armed viewer sees and controls one of the host's own displays. While it is live the host shows an unmissable indicator naming the viewer, with a Stop control, and keeps a record of the session. With ask-first on, someone who used the host recently is asked and must agree. The viewer may change the display's resolution among the modes macOS offers; the original mode is restored when the session ends, retried if the first restore fails, and restored again when the host quits. A locked host is unlocked by typing: keystrokes reach the lock screen's password field like any other typing.

## Sub-features

- `hs-start` the session starts on the host screen and frames reach the viewer.
- `hs-input` the viewer's pointer and keys reach the host display.
- `hs-lock-typing` while the host is locked, keys, clicks and scrolls are posted at the HID event tap, so typing reaches the lock screen. Screen Sharing is not needed. The host logs which tap it posts at (see Gotchas).
- `hs-indicator` the on-host badge: expanded at start, shrunk, collapsed to a pill.
- `hs-ask-first` the presence prompt: Allow / Don’t Allow, thirty-second timeout.
- `hs-refusals` the viewer's sentence when a host-screen connect never becomes a session.
- `hs-mode` a requested display mode is applied and the previous one restored.
- `hs-sharp-screen` on a host with no monitor, the session gets a 1920x1080 points at 2x private display in place of macOS's placeholder; it offers no display modes and is released 10 seconds after the last session ends.
- `hs-relock` a session that unlocked the host from the viewer locks it again at the end, unless someone is at the machine; a host started after automatic login locks itself.
- `hs-record` the host's last-session record, clean or reconciled after a crash.

## How to get to it (user POV)

- Viewer: Your Machines, pick a paired machine. It starts on the host screen when one is offered.
- Viewer, live session: the Resolution menu to change the display mode; the Screen menu to switch screens.
- Host: the badge appears on its own; Stop is on the badge and in the host window.

## Driving it with verify-sensorium

Preconditions:

- Baseline from `README.md`.
- For `hs-start`, `hs-input`, `hs-mode` live: an approved opt-in integration test, doctor's `preconditions met`, and the packaged host holding Screen Recording and Accessibility.

- **Indicator.** A session starts. Run `.claude/skills/verify-sensorium/scripts/render.sh host-screen host-screen-badge-1-expanded.png host-screen-badge-2-shrunk.png host-screen-badge-3-collapsed.png host-screen-presence-prompt-1-short.png host-screen-presence-prompt-2-long-device-name.png host-screen-presence-prompt-3-long-display-label.png host-window-7-connected-host-screen.png host-window-12-last-session-clean-stop.png host-window-13-last-session-not-clean.png viewer-status-6-ended-not-allowed-natural.png viewer-status-7-ended-presence-check-required-natural.png viewer-status-8-ended-presence-declined-natural.png viewer-status-9-ended-presence-unanswered-natural.png viewer-status-10-ended-display-unavailable-natural.png viewer-status-13-ended-session-active-natural.png viewer-status-5-ended-canvas-session-active-natural.png viewer-status-11-ended-retry-needs-person-natural.png viewer-status-12-ended-resume-refused-natural.png viewer-status-14-ended-unrecognised-reason-natural.png viewer-status-14-ended-long-name-not-allowed-natural.png viewer-status-16-private-desktop-offered-natural.png`. All `ok:`. The badge names the viewer and offers Stop in each of its three sizes.
- **Ask first.** Read the three `host-screen-presence-prompt-*` files. Each names the device and display, offers Allow and Don’t Allow (the default), and says `Don’t Allow will be chosen automatically in 0:30.`; long names wrap inside the panel.
- **Refusals at viewer.** Read the `viewer-status-*-ended-*` files. Each says in plain words why nothing is shown (not allowed, could not ask, declined, nobody answered within thirty seconds, display unavailable, already in use, an earlier private desktop session). `-11-` reads `NOT STARTED` for a connection that dropped before the screen came up; `-12-` reads `SESSION ENDED` for one that could not resume. A host that offers a private desktop adds Connect to a Private Desktop beside Your Machines (`-16-`). The `-14-` files check that long names wrap and that an unknown reason still reads as a sentence.
- **Record.** Read `host-window-12-...` and `-13-...`. Device, display and times; the crash case says it has no stop time rather than inventing one.
- **Live stream, input and mode (opt-in).** Run `Scripts/run-real-local-host-screen-smoke.sh` unsandboxed, then `.claude/skills/verify-sensorium/scripts/keep-smoke-evidence.sh host-screen live`. Exit 0 and `PASS: real local host screen smoke`. `host.log` contains `host screen started for` and `host-screen capture started`; the script prints `host_screen_frames=` above 0, `pointer_moved=yes`, `text_typed=yes`, `mode_applied=` not `no` (`skipped-single-mode` means the display offers one mode and nothing changed), `mode_restored=` not `no`; `display-inventory-pre.json` and `-post.json` match.
- **Lock-screen typing (opt-in, locks the machine).** Needs approval to lock this machine and leave it locked. Run `SENSORIUM_ALLOW_LOCK=1 Scripts/run-real-local-lock-typing-smoke.sh` unsandboxed, then `.claude/skills/verify-sensorium/scripts/keep-smoke-evidence.sh lock-typing <label>`. Exit 0, `PASS: real local lock typing smoke`, then `This machine is left locked; unlock it yourself.` `probe.log` has `screen_locked=yes` and `lock_typing_field_changed=yes`. `host.log` has `host screen input: locked, posting at the HID tap, Accessibility on`, or, when it started unlocked, `unlocked, posting at the session tap` followed by `now locked, posting at the HID tap`. Look at `.build/real-local-lock-typing-smoke/shots/lock-before-typing.png` and `lock-after-typing.png`: the password field is empty before and holds five dots after. Without `SENSORIUM_ALLOW_LOCK=1` it exits 2 with `REFUSED:`.
- **Logic.** Run `./Scripts/run-unit-tests.sh` (unsandboxed). No `FAIL`; the `HostScreen*` groups in the Host runner cover arming, ask-first, indicator, mode restore and the session log; `LockScreenInputTapTests`, `HostScreenInputDiagnosticsTests`, `HostSessionLogTests`, the `SharpScreen*` groups, the `HostScreenRelock*` groups and `HostAutoLoginLockAtStartTests` cover lock-screen input, its log lines, the sharp screen and relocking.

## Gotchas

- A locked screen makes the host-screen smoke report `text_typed=no` and stream the lock screen. Doctor catches it; never unlock.
- The lock-typing smoke is the exception: it locks the machine itself, so doctor's `screen locked` blocker does not apply to it; its port check does. It has no idle wait, so run it only when nobody is using the machine. Both smokes bind 7783; never run them together.
- Its lock-screen shots stay in `.build/real-local-lock-typing-smoke/shots/` and are not copied into evidence, because the lock screen can show the account name. Cite them by path and look at them before the next run overwrites them.
- A FAIL can be the person at the machine unlocking it during the run. Check the unified log for a `loginwindow` unlock at that time before blaming the code.
- `host screen input` lines are the only readable session lines in the unified log: `/usr/bin/log show --style compact --last 30m --predicate 'subsystem == "com.sensorium.host" AND category == "session"'`. Every other line shows as `<private>`. `host screen input dropped: <cause>` means input never reached the screen. Use `/usr/bin/log`; the shell's `log` builtin shadows it in zsh.
- Exit 3 with `BLOCKED:` means someone used the machine recently, a permission is missing, or the display is asleep. Report it; do not retry in a loop.
- The smoke waits up to 15 minutes for idle input. Run it in the background and do not touch the machine meanwhile.
- The host-screen smoke changes the real display's mode and must put it back. If `mode_restored` is missing or the inventories differ, stop and report; do not attempt a repair.
- The sharp screen and relocking have no render and no smoke; only their unit tests prove them.
- Arming in both smokes is written straight into the throwaway home by the probe. It does not prove the host window's sharing switch; that is the Host runner's `PairedMachinesSharingToggleTests`.
