import Foundation

/// The words Sensorium Host puts on a control, and the words the viewer
/// quotes when it tells someone to use that control. One spelling.
/// `Scripts/check-host-control-labels.py` fails when another source file
/// types these words again, or when the viewer's refusal copy stops
/// reading them from here.
public enum HostControlLabels {
    /// The per-machine switch that allows a host screen.
    public static let shareHostScreen = "Share host screen"

    /// The accessibility name of that switch for one paired machine.
    public static func shareHostScreen(with machine: String) -> String {
        "\(shareHostScreen) with \(machine)"
    }

    /// The per-machine control that asks before a screen is shared while
    /// someone is at this machine.
    public static let askMeFirstIfThisMachineIsInUse = "Ask me first if this machine is in use"
}
