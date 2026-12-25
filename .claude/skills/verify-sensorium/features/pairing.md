# Pairing

The person at the host reveals a six-digit pairing code in Sensorium Host; the person at the viewer adds the machine, picked from their tailnet or typed by address, and types the code. A device pairing for the first time is armed for the host's screen at once; from then on it connects without a code. A wrong, expired or used-up code is refused in words the person can act on.

## Sub-features

- `pair-reveal-code` the host shows a code with a countdown on request, and hides it again.
- `pair-intent` the moment the viewer reaches its code step, the host shows a code by itself and says `<name> is asking to pair.`
- `pair-waiting` once the code is accepted, the host reads WAITING, `Waiting for <name> to finish pairing`, until that machine connects.
- `pair-picker` the viewer's add step lists tailnet devices, online and offline.
- `pair-picker-states` loading, Tailscale unreachable, Tailscale not installed, no other devices.
- `pair-code-entry` code field for a picked machine, filling in as digits are typed, with an optional name.
- `pair-manual-address` typing an address by hand adds an address field above the code.
- `pair-refused` the host refuses the code and the viewer says why: wrong code, expired, already used, or too many wrong tries.
- `pair-live` a real pairing over the network, followed by a session without a code.

## How to get to it (user POV)

- Host: Sensorium Host window, Show Pairing Code. Also the host's menu-bar panel while a code is live.
- Viewer: Your Machines, Add a Machine, pick a device or type an address, type the code.

## Driving it with verify-sensorium

Preconditions:

- Baseline from `README.md`.
- For `pair-live` only: an approved opt-in integration test and doctor's `preconditions met`.

- **Reveal code at host.** Choose Show Pairing Code. Run `.claude/skills/verify-sensorium/scripts/render.sh pairing host-window-3-ready-no-machines-paired.png host-window-4-pairing-code-shown.png host-menu-panel-3-pairing.png viewer-add-1-picker.png viewer-add-1b-picker-loading.png viewer-add-1c-picker-tailscaled-unreachable.png viewer-add-1d-picker-tailscaled-unreachable-tailscale-installed.png viewer-add-1e-picker-tailscale-not-installed.png viewer-add-1f-picker-no-other-devices.png viewer-add-2-code.png viewer-add-2b-code-typed-1.png viewer-add-2b-code-typed-6.png viewer-add-3-code-manual.png viewer-add-4-pairing-failed.png host-window-5-waiting-for-pairing.png`. All `ok:`. Compare `host-window-3-...` (button) with `host-window-4-...` (six digits and a countdown in its place).
- **Pick a machine at viewer.** Choose Add a Machine. Read `viewer-add-1b-picker-loading.png` then `viewer-add-1-picker.png`. One online and two offline devices are listed.
- **Picker failures.** Read `viewer-add-1c-...`, `-1d-...`, `-1e-...`. Each says what is wrong and offers the one way on (Open Tailscale where it is installed).
- **Nothing else on the tailnet.** Read `viewer-add-1f-...`. Not an error: one sentence saying nothing else is on the tailnet yet, with Look Again and Enter Address Manually….
- **Type the code.** Read `viewer-add-2-code.png`, and `viewer-add-3-code-manual.png` for the typed-address path. The manual path adds an address field above the code. `viewer-add-2b-code-typed-1.png` through `-6.png` show the field filling in, grouped `418 297` when full.
- **Wrong code.** Read `viewer-add-4-pairing-failed.png`. `Wrong code.` in red under the code field's hint, then `Check the six digits on <machine> and try again.`; the typed code and the optional name stay filled, with Pair and Back.
- **Code accepted.** Read `host-window-5-waiting-for-pairing.png`. `WAITING`, `Waiting for Kestrel Laptop to finish pairing.`, `Code accepted. Kestrel Laptop is connecting.`
- **Protocol.** Run `./Scripts/run-unit-tests.sh` (unsandboxed). No `FAIL`; `PairingProtocolTests`, `HostConnectionAndPairingTests` and `PairingSignatureRequirementTests` cover code expiry, signed requests and refusal reasons; `PairingCodeRevealTests` covers the code shown by itself with `<name> is asking to pair.`
- **Live pairing (opt-in).** Run `Scripts/run-real-local-host-screen-smoke.sh`, then `.claude/skills/verify-sensorium/scripts/keep-smoke-evidence.sh host-screen pairing`. `host.log` contains `Pairing code:` and `probe.log` contains `host_screen_probe_paired=yes`; the later `enter` step connects with no code.

## Gotchas

- The live smoke pairs a probe, not the Sensorium.app window, through the packaged host's `pair` verb. It proves the ceremony and the wire, not the add-machine window.
- The running host arms a device the first time it pairs (`armOnPairing` in `sensoriumd`); pairing again never re-arms a device the person at the host turned off. The headless `pair` verb the smoke uses skips that step, so the smoke writes the arming record inside its throwaway home through the host's own store.
- A pairing code expires. A slow manual step gets `code-expired`, and the viewer says `That code has expired.` / `Show a new one on <machine>.`; that is correct behavior.
- Never pair anything with the installed host on port 7777.
- The code shown by itself on `pair-intent` has no render; only `PairingCodeRevealTests` covers it.
