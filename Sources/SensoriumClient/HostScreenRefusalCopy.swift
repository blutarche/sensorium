import Foundation
import SensoriumCore

/// What a `hostScreenRequest`'s refusal says, in plain words -- design
/// §6.3's own discipline: a failed check ends the whole session, and the
/// reason it ended is said, not logged. Named reasons only; an unknown one
/// is quoted rather than translated, the same discipline
/// `DisplayCountRefusalCopy` already follows for the Displays menu's own
/// refusals -- inventing a cause for a token this build has never seen
/// would be a guess dressed as an explanation.
///
/// Every line is read under a headline that already names the host, so a
/// line names it only where the sentence needs a subject; otherwise "that
/// machine" is it.
public enum HostScreenRefusalCopy {
    /// Minted here rather than sent by the host: the host's offer held no
    /// screen, and a session never falls back to a canvas on its own.
    public static let noneAvailableReason = "host-screen-none-available"

    /// Minted here rather than sent by the host: an automatic redial after a
    /// request was sent, holding no resume ticket, never reaches that machine.
    public static let retryNeedsPersonReason = "host-screen-retry-needs-person"

    /// Whether a refusal means the host screen never came up, so a window
    /// that was live on another target before it has not had a host-screen
    /// session end.
    public static func screenNeverCameUp(reason: String) -> Bool {
        reason == retryNeedsPersonReason
    }

    /// Where a person picks a host screen: the Screen menu, in the menu bar
    /// on both platforms.
    public static let screenControlName = "the Screen menu"

    /// What a line calls the host when its caller has no name for it.
    public static let genericHostLabel = "that machine"

    /// The per-machine switch that allows a host screen.
    /// `HostControlLabels.shareHostScreen` is the spelling the host shows.
    private static let hostScreenSwitchName = HostControlLabels.shareHostScreen

    /// The per-machine switch that asks the person at the host before a
    /// screen is shared. `HostControlLabels.askMeFirstIfThisMachineIsInUse`
    /// is the spelling the host shows.
    private static let askFirstSwitchName = HostControlLabels.askMeFirstIfThisMachineIsInUse

    // These lines are shown under the status panel whose accent button is
    // Try Again, and again as a row's failure fragment in Your Machines, so
    // the way back is always "trying again": it names what that does and
    // names no button. Another path (Your Machines, the Screen menu) is
    // offered only as the alternative to it.
    //
    // A line never names a specific recovery through a private desktop,
    // since that is opt-in and off by default (`HostPrivateDesktopSetting`):
    // a machine that refuses a host screen may well refuse a private desktop
    // too. `ViewerSessionStateMachine` puts that button on screen only when
    // the machine offers it.
    /// `hostLabel` is the host's name as the person gave it, used only where
    /// a sentence needs a subject; leave it out where the caller has none.
    public static func line(reason: String, hostLabel: String = genericHostLabel) -> String {
        let isGeneric = hostLabel == genericHostLabel
        let host = isGeneric ? hostLabel : ViewerCopyWrapping.name(hostLabel)
        let subject = isGeneric ? "That machine" : host
        switch reason {
        case noneAvailableReason:
            return "\(subject) has no screen to share right now. Trying again asks for its screen once more."
        case "canvas-session-active":
            return "An earlier private desktop session was still active. It has now ended. "
                + "Trying again asks for the host screen once more."
        case "host-screen-not-allowed":
            return "\(subject) has \u{201C}\(ViewerCopyWrapping.control(hostScreenSwitchName))\u{201D} turned off for "
                + "this machine. Someone there can turn it on. Trying again then asks for its screen."
        case "host-screen-presence-declined":
            return "The person at \(host) chose not to share its screen this time. "
                + "Trying again asks them once more."
        case "host-screen-presence-unanswered":
            return "No one at \(host) answered the request within thirty seconds. Trying again asks once more."
        case "host-screen-presence-check-required":
            return ViewerCopyWrapping.keepingLastTwoWordsTogether(
                "\u{201C}\(ViewerCopyWrapping.control(askFirstSwitchName))\u{201D} is on, but Sensorium Host "
                    + "on \(host) could not show its prompt. Someone there can quit and reopen Sensorium Host. "
                    + "Trying again then asks once more."
            )
        case "host-screen-display-unavailable":
            return "The screen you chose is no longer available. Trying again asks for it once more."
        case retryNeedsPersonReason:
            return "The connection dropped before the screen came up. Trying again requests the screen once more."
        case "host-screen-resume-refused":
            // The host ended or never knew the session this resume named: a
            // Stop at the host, a restart, or a changed arming record. The
            // viewer does not start a new session on its own; Try Again does,
            // because the refused ticket is dropped and the next connect
            // presents none.
            return "The connection was interrupted and could not resume. Trying again starts a new session."
        case "host-screen-resume-expired":
            // An expired resume starts a fresh session by itself, so this
            // line is shown only when that fresh attempt is itself answered
            // this way, or by a viewer that does not start one.
            return "The connection was away too long to resume. Trying again starts a new session."
        case "host-screen-session-active":
            return "An earlier host-screen session was still active. It has now ended. "
                + "Trying again asks for the host screen once more."
        case "host-screen-already-live":
            // "Another window here" is a real cause, not a hypothetical one:
            // `HostScreenLiveSessionRegistry.admit` keys its one-live-session
            // claim on the device's public key alone, so a second window or
            // launch under the same paired identity trips this exactly as a
            // genuinely stale entry does. Thirty seconds matches the
            // viewer's own `ClientControlDialing.defaultHostSilenceTimeout`,
            // which redials by then, and the host's own, shorter
            // `HostNetworkSession.defaultViewerSilenceTimeout` has already
            // freed the slot before that redial lands.
            return "\(subject) still shows an earlier session as live. If another "
                + "window here is showing its screen, use that one. Otherwise it clears within thirty "
                + "seconds, and trying again then asks for the screen."
        default:
            return "\(subject) gave a reason this version of Sensorium does not know: "
                + "\(ViewerCopyWrapping.quoted(reason)). Update both apps. "
                + "Trying again then asks for its screen once more."
        }
    }

    /// What a refused change of the host screen's own resolution says --
    /// docs/ux-spec.md's rule that a refusal is said in the window in plain
    /// words with its reason. Unlike every line above, this one never ends
    /// a session: it appears as a transient notice over a picture that is
    /// still live, so it names the machine itself rather than relying on a
    /// headline above it.
    public static func modeRefusalLine(reason: String, hostLabel: String = "The other machine") -> String {
        let host = ViewerCopyWrapping.name(hostLabel)
        let line: String
        switch reason {
        case HostScreenModeRefusalReason.failed:
            line = "\(host) could not change its screen\u{2019}s resolution. It is back to what it was."
        case HostScreenModeRefusalReason.unknown:
            line = "\(host) no longer offers that resolution for its screen. Choose another from "
                + "\(ViewerCopyWrapping.control(screenControlName))."
        case HostScreenModeRefusalReason.notLive:
            line = "\(host) is no longer showing this machine its screen, so its resolution did not change."
        default:
            line = "\(host) would not change its screen\u{2019}s resolution, and gave a reason this version "
                + "of Sensorium does not know: \(ViewerCopyWrapping.quoted(reason)). "
                + "Update both apps, then try again."
        }
        return ViewerCopyWrapping.keepingLastTwoWordsTogether(line)
    }
}
