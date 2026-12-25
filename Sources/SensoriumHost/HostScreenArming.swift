import Foundation
import SensoriumCore

/// A display's identity for arming, stable enough to survive a restart.
/// `CGDirectDisplayID` cannot be used here: it is not stable across sleep or
/// replug. This reuses the same EDID vendor/model pair
/// `PhysicalDisplayEvidence` already reads off `DisplaySnapshot` to tell a
/// display Sensorium created from one it did not. It does not disambiguate
/// two identical monitors of the same model; `DisplayInventory` carries no
/// finer identity.
public struct HostScreenDisplayIdentity: Codable, Equatable, Hashable, Sendable {
    public var vendorNumber: UInt32
    public var modelNumber: UInt32

    public init(vendorNumber: UInt32, modelNumber: UInt32) {
        self.vendorNumber = vendorNumber
        self.modelNumber = modelNumber
    }

    /// A sharp screen answers to the placeholder's identity, since it only
    /// ever stands in for the placeholder: a viewer that chose the
    /// placeholder last time finds the same entry on its next offer, and a
    /// resume ticket minted for one admits the other.
    public init(_ snapshot: DisplaySnapshot) {
        if SharpScreen.isSharpScreen(snapshot) {
            vendorNumber = PhysicalDisplayEvidence.headlessStandInVendor
            modelNumber = PhysicalDisplayEvidence.headlessStandInModel
        } else {
            vendorNumber = snapshot.vendorNumber
            modelNumber = snapshot.modelNumber
        }
    }

    /// Opaque to a viewer and not secret: an EDID vendor/model pair
    /// identifies a display model, not a person.
    public var wireStableIdentifier: String {
        String(format: "%08x-%08x", vendorNumber, modelNumber)
    }
}

/// Why one of this machine's displays is missing from what `offerHostScreenList`
/// actually offers -- the same five gaps, decided by `HostScreenOfferEligibility`
/// alone, so the operator log and the Host Setup window never disagree about why.
public enum HostScreenOfferGapReason: Equatable, Sendable {
    /// `CGDisplayIsOnline` is false: genuinely disconnected, not merely
    /// quiet. `DisplayInventory.online()` still lists a sleeping or mirrored
    /// display, so this case means neither of those.
    case notOnline
    /// `CGDisplayIsAsleep`: online, physically present, showing nothing
    /// right now, and nothing else standing in its way. Told apart from
    /// `notOnline` precisely so a display that is asleep only at the moment
    /// of one offer reads as recoverable rather than gone -- this is the one
    /// gap waking a display can close.
    case asleep
    /// `CGDisplayMirrorsDisplay` names another display: this one shows that
    /// display's picture, never its own, so it is never a legitimate
    /// host-screen target.
    case mirrored
    /// macOS's headless stand-in, online beside a display a person can see.
    /// It is what macOS keeps online while no monitor is drawing, and it is
    /// offered only when it is the only display this machine has.
    case headlessStandIn
    /// The display is a canvas Sensorium itself created, never a display a
    /// person could be looking at.
    case createdBySensorium

    /// The plain-words reason an operator log line or a paired-machine row
    /// names this gap by.
    public var words: String {
        switch self {
        case .notOnline:
            "not online"
        case .asleep:
            "asleep"
        case .mirrored:
            "mirrored"
        case .headlessStandIn:
            "stand-in for a monitor that is online"
        case .createdBySensorium:
            "created by Sensorium"
        }
    }
}

/// Which of this machine's displays an armed machine may be offered. Arming is
/// per machine, exactly as it is for the screen sharing macOS ships: a
/// machine armed here may be offered whatever this machine has when a session
/// starts, including a monitor attached after this host launched. Nothing
/// here reads the arming record, and nothing here is reachable from the
/// wire.
///
/// A session canvas Sensorium itself created is the one display that never
/// qualifies. `CanvasDisplayIdentity.vendorID` is what tells it apart, so a
/// host whose only screen is a canvas offers nothing rather than offering
/// its own canvas back.
public enum HostScreenOfferEligibility {
    /// A display that can be captured and shown right now: not ours, online,
    /// awake, and showing its own picture rather than another display's.
    public static func isOfferable(_ display: DisplaySnapshot, among displays: [DisplaySnapshot]) -> Bool {
        offerGapReason(for: display, among: displays) == nil
    }

    /// Every display in `displays` that `isOfferable` accepts, in the order
    /// given.
    public static func offerable(from displays: [DisplaySnapshot]) -> [DisplaySnapshot] {
        displays.filter { isOfferable($0, among: displays) }
    }

    /// Why `display` cannot be offered right now, `nil` when it can. A
    /// canvas answers `.createdBySensorium` rather than `nil`, so a caller
    /// that hands one in is never told it is offerable. The one display
    /// Sensorium created that can be offered is a sharp screen standing
    /// where the placeholder would (`SharpScreen.standsInForPlaceholder`).
    ///
    /// Mirroring is answered before sleep, so `.asleep` means sleep is the
    /// only thing in the way. That is what lets the wake path treat this one
    /// answer as "waking this display would make it offerable", rather than
    /// waking a mirror no session could stream however awake it gets.
    ///
    /// `displays` is every display this machine has online, `display`
    /// included. It decides whether a headless stand-in is the only display
    /// or sits beside one a person can see.
    public static func offerGapReason(
        for display: DisplaySnapshot,
        among displays: [DisplaySnapshot]
    ) -> HostScreenOfferGapReason? {
        if PhysicalDisplayEvidence.isSensoriumCanvas(display),
           !SharpScreen.standsInForPlaceholder(display, among: displays) {
            return .createdBySensorium
        }
        if !display.online {
            return .notOnline
        }
        if display.mirrorsDisplay != 0 {
            return .mirrored
        }
        if PhysicalDisplayEvidence.isHeadlessStandIn(display),
           displays.contains(where: {
               $0.id != display.id && $0.online && !PhysicalDisplayEvidence.isSensoriumCanvas($0)
           }) {
            return .headlessStandIn
        }
        if display.asleep {
            return .asleep
        }
        return nil
    }
}

/// One device's grant to drive this machine's host screen.
///
/// `devicePublicKey` matches the key `ApprovedDeviceStoring` already holds
/// for the same device. This is deliberately a separate record from
/// `approved-devices.json` rather than a field folded into it: that file's
/// single meaning, *this device may connect*, should not be overloaded with
/// *this device may drive my screen*.
public struct HostScreenDeviceArming: Codable, Equatable, Sendable {
    public var devicePublicKey: Data
    /// The device's name as this machine knew it when arming, never a value
    /// read back from a live connection. A name the person at this machine
    /// chooses later lives in `ApprovedDeviceStoring.customName` and is
    /// shown in place of this one; renaming never rewrites this record.
    public var deviceName: String
    public var armedAt: Date
    /// Whether this device's own session should still ask the person at
    /// this machine when it saw recent local input. Arming a machine is
    /// itself the consent this feature needs; asking first is an extra the
    /// person arming may switch on, so this defaults to `false`.
    public var asksWhenSomeoneIsUsingThisMachine: Bool

    public init(
        devicePublicKey: Data,
        deviceName: String,
        armedAt: Date,
        asksWhenSomeoneIsUsingThisMachine: Bool = false
    ) {
        self.devicePublicKey = devicePublicKey
        self.deviceName = deviceName
        self.armedAt = armedAt
        self.asksWhenSomeoneIsUsingThisMachine = asksWhenSomeoneIsUsingThisMachine
    }

    /// No key for the per-display list or the credential strengths an
    /// earlier version wrote: arming is per machine, and a key nothing
    /// decodes is a key a file may still carry. An existing record keeps
    /// working, and is written back without them.
    private enum CodingKeys: String, CodingKey {
        case devicePublicKey, deviceName, armedAt
        case asksWhenSomeoneIsUsingThisMachine
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        devicePublicKey = try container.decode(Data.self, forKey: .devicePublicKey)
        // Cleaned on every read: a name stored before `DeviceName` existed, or
        // edited on disk, must not reach the badge, prompt or session record.
        let storedName = try container.decode(String.self, forKey: .deviceName)
        deviceName = DeviceName.sanitized(storedName)
            ?? ApprovedDeviceDisplayName.fingerprint(of: devicePublicKey)
        armedAt = try container.decode(Date.self, forKey: .armedAt)
        asksWhenSomeoneIsUsingThisMachine = try container.decodeIfPresent(
            Bool.self, forKey: .asksWhenSomeoneIsUsingThisMachine
        ) ?? false
    }
}

extension HostScreenDeviceArming {
    /// Host screen's own default: a machine that pairs is armed at once,
    /// for this machine's displays as they stand whenever a session starts.
    ///
    /// `HostScreenArmingCoordinator.toggle(isOn: true)` in `sensoriumd`
    /// builds through this exact function rather than repeating the same
    /// checks, so the two paths that can ever arm a device cannot drift
    /// apart.
    public static func onPairing(
        devicePublicKey: Data,
        approvedStore: any ApprovedDeviceStoring,
        now: Date
    ) -> HostScreenDeviceArming {
        HostScreenDeviceArming(
            devicePublicKey: devicePublicKey,
            // The reported name only: a name chosen at this machine is read
            // fresh wherever the device is named, so clearing it takes
            // effect without rewriting this record.
            deviceName: approvedStore.name(for: devicePublicKey)
                ?? ApprovedDeviceDisplayName.fingerprint(of: devicePublicKey),
            armedAt: now,
            asksWhenSomeoneIsUsingThisMachine: false
        )
    }
}

/// Every device currently armed for host screen. Empty is the ordinary,
/// safe state this machine starts in and returns to once every device is
/// disarmed.
public struct HostScreenArming: Codable, Equatable, Sendable {
    public var devices: [HostScreenDeviceArming]
    /// Whether this machine has already armed the machines that were
    /// paired with it. Pairing arms host screen, so that is done once,
    /// and recorded here so a later read cannot undo a person turning
    /// one machine back off. Absent from a file written before this was
    /// recorded, where `false` is the honest answer.
    public var everyPairedMachineArmed: Bool

    public init(
        devices: [HostScreenDeviceArming] = [],
        everyPairedMachineArmed: Bool = false
    ) {
        self.devices = devices
        self.everyPairedMachineArmed = everyPairedMachineArmed
    }

    private enum CodingKeys: String, CodingKey {
        case devices, everyPairedMachineArmed
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        devices = try container.decode([HostScreenDeviceArming].self, forKey: .devices)
        everyPairedMachineArmed = try container.decodeIfPresent(
            Bool.self, forKey: .everyPairedMachineArmed
        ) ?? false
    }
}

/// Where arming is read and written, and the one property this whole
/// feature depends on: **host-set only**. `writeCount` exists so a test can
/// prove a session driven entirely by wire messages never moves it. This
/// type is never handed to `HostSessionController` or
/// `HostSessionCoordinator`; there is no mutating API for either to be
/// handed in the first place.
///
/// Stored as `~/Library/Application Support/Sensorium/host-screen-arming.json`
/// by `sensoriumd`: this is a policy record, not a secret, and its owner
/// should be able to read it with `cat`. Deleting the file is not a
/// revocation: pairing is what arms host screen, so a file that is not
/// there is a machine that has not yet armed the machines paired with it,
/// and the next launch arms them. Turning one machine off, which
/// `disarm` records, is how a person revokes.
public final class HostScreenArmingStore {
    private let url: URL
    private let log: (String) -> Void
    private var reportedUnreadableFile = false
    public private(set) var writeCount = 0

    public init(url: URL, log: @escaping (String) -> Void = { print("Sensorium host: \($0)") }) {
        self.url = url
        self.log = log
    }

    /// A file that is not there is a machine that has not armed anything
    /// yet, and reads as the empty default. A file that is there and cannot
    /// be decoded is a different thing entirely: reading it as the empty
    /// default would say the one-time arming below had never run, and the
    /// next `armEveryPairedMachine` would arm every paired machine again,
    /// including every one the person at this host had turned off. So an
    /// unreadable file arms nothing and counts as already migrated, and the
    /// person is told once which file it was, so re-arming is their own
    /// deliberate act.
    public func load() -> HostScreenArming {
        guard let data = try? Data(contentsOf: url) else {
            return HostScreenArming()
        }
        guard let arming = try? JSONDecoder().decode(HostScreenArming.self, from: data) else {
            if !reportedUnreadableFile {
                reportedUnreadableFile = true
                log("host screen: the arming record at \(url.path) could not be read. No machine is armed for host screen until you arm one again in the host window.")
            }
            return HostScreenArming(devices: [], everyPairedMachineArmed: true)
        }
        return arming
    }

    private func save(_ arming: HostScreenArming) {
        writeCount += 1
        guard let data = try? JSONEncoder().encode(arming) else {
            return
        }
        try? OwnerOnlyFileWrite.write(data, to: url)
    }

    /// Arms `device`, replacing any earlier arming for the same public key
    /// rather than accumulating two records for one device.
    public func arm(_ device: HostScreenDeviceArming) {
        var arming = load()
        arming.devices.removeAll { $0.devicePublicKey == device.devicePublicKey }
        arming.devices.append(device)
        save(arming)
    }

    /// Disarms one device. Absent is not an error: disarming a device that
    /// was never armed, or armed twice from two racing clicks, both leave
    /// the same end state.
    public func disarm(devicePublicKey: Data) {
        var arming = load()
        arming.devices.removeAll { $0.devicePublicKey == devicePublicKey }
        save(arming)
    }

    /// Removing a paired device removes its arming with it. Same operation
    /// as `disarm`; a distinct name at the
    /// call site in the "Remove paired device" flow, so that flow reads as
    /// what it is rather than as an arming decision.
    public func revoke(devicePublicKey: Data) {
        disarm(devicePublicKey: devicePublicKey)
    }

    /// Arms every machine paired with this one, once: pairing is what
    /// arms host screen, so a machine that paired before this machine
    /// recorded arming that way is armed here the first time this is
    /// called. Later calls do nothing, so a device the person at this
    /// machine turned off afterwards stays off across restarts.
    public func armEveryPairedMachine(approvedStore: any ApprovedDeviceStoring, now: Date) {
        var arming = load()
        guard !arming.everyPairedMachineArmed else { return }
        let alreadyKnown = Set(arming.devices.map(\.devicePublicKey))
        for key in approvedStore.load() where !alreadyKnown.contains(key) {
            arming.devices.append(HostScreenDeviceArming.onPairing(
                devicePublicKey: key,
                approvedStore: approvedStore,
                now: now
            ))
        }
        arming.everyPairedMachineArmed = true
        save(arming)
    }

    /// The person arming a device's own choice of whether their machine
    /// should still ask when it saw recent local input. Absent from
    /// `devices` is not an error -- there is nothing to flip on a device
    /// that is not armed at all -- and this leaves the rest of that
    /// device's own record untouched.
    public func setAsksWhenInUse(devicePublicKey: Data, _ asksWhenInUse: Bool) {
        var arming = load()
        guard let index = arming.devices.firstIndex(where: { $0.devicePublicKey == devicePublicKey }) else {
            return
        }
        arming.devices[index].asksWhenSomeoneIsUsingThisMachine = asksWhenInUse
        save(arming)
    }
}

/// What the menu bar and the Host Setup window say about arming, decided
/// once here so both draw the same words. Deliberately AppKit-free, so the
/// words are testable without a window server.
public enum HostScreenArmingPresentation {
    public struct DeviceLine: Equatable, Sendable {
        public let devicePublicKey: Data
        public let deviceName: String

        public init(devicePublicKey: Data, deviceName: String) {
            self.devicePublicKey = devicePublicKey
            self.deviceName = deviceName
        }
    }

    /// One line per armed device, in the order they were armed. Empty when
    /// nothing is armed, which the menu bar and the Host Setup window both
    /// read as "show nothing extra." `hostChosenName` is the name the person
    /// at this machine chose for a device, which wins over the arming
    /// record's own.
    public static func lines(
        for arming: HostScreenArming,
        hostChosenName: (Data) -> String? = { _ in nil }
    ) -> [DeviceLine] {
        arming.devices.map { device in
            DeviceLine(
                devicePublicKey: device.devicePublicKey,
                deviceName: hostChosenName(device.devicePublicKey) ?? device.deviceName
            )
        }
    }

    /// One row per paired machine, every machine that has ever paired, not
    /// only the ones currently sharing a real screen. `approvedDevices` is
    /// every key `ApprovedDeviceStoring` holds,
    /// paired with the name to show for it (the one chosen at this machine,
    /// else the one it reported); `arming` says which of them is
    /// currently sharing.
    public struct PairedMachineRow: Equatable, Sendable {
        public let devicePublicKey: Data
        public let deviceName: String
        /// "Key 5DB742A2" -- a small secondary line telling apart two machines
        /// someone happened to name alike, or that reported no name at all.
        public let keyFingerprintLine: String?
        public let isSharingRealScreen: Bool
        /// "May share Built-in Display.", the permission, not a live share.
        /// Names the displays this machine could hand this machine right now,
        /// since arming is per machine; `nil` when there are none.
        public let sharedDisplaysLine: String?
        /// The display names `sharedDisplaysLine` lists, one each, so a view
        /// that wraps the line can keep each name whole. Empty when there is
        /// no line.
        public let sharedDisplayLabels: [String]
        /// Why this row has no `sharedDisplaysLine`: this machine has displays,
        /// but none of them can be shared right now. `nil` whenever
        /// `sharedDisplaysLine` has something to say instead, this row is
        /// not sharing, or the caller passed no display list to judge.
        public let notOfferedReason: String?
        /// Whether this device's own sharing session still asks the person
        /// at this machine when it saw recent local input. `false` for a row
        /// that is not sharing -- there is no arming record to read it from.
        public let asksWhenInUse: Bool

        public init(
            devicePublicKey: Data,
            deviceName: String,
            keyFingerprintLine: String? = nil,
            isSharingRealScreen: Bool,
            sharedDisplaysLine: String? = nil,
            sharedDisplayLabels: [String] = [],
            notOfferedReason: String? = nil,
            asksWhenInUse: Bool = false
        ) {
            self.devicePublicKey = devicePublicKey
            self.deviceName = deviceName
            self.keyFingerprintLine = keyFingerprintLine
            self.isSharingRealScreen = isSharingRealScreen
            self.sharedDisplaysLine = sharedDisplaysLine
            self.sharedDisplayLabels = sharedDisplayLabels
            self.notOfferedReason = notOfferedReason
            self.asksWhenInUse = asksWhenInUse
        }
    }

    /// The title of a paired machine that never reported a name and was never
    /// given one here. Its key line tells it apart from any other such machine.
    public static let unnamedMachineTitle = "Unnamed machine"

    /// The checkbox label under a sharing row's toggle, shared so the Host
    /// Setup window and any test asserting on it read the same words.
    public static let asksWhenInUseLabel = HostControlLabels.askMeFirstIfThisMachineIsInUse

    /// One row per approved device, in `ApprovedDeviceStoring`'s own order.
    /// `activeDisplays` is this machine's own displays right now, which is
    /// what an armed row names: arming is per machine, so what a machine
    /// may share is decided afresh from that list. Passing none leaves an
    /// armed row silent about displays rather than claiming this machine
    /// has none.
    public static func pairedMachineRows(
        approvedDevices: [(publicKey: Data, name: String?)],
        arming: HostScreenArming,
        activeDisplays: [DisplaySnapshot] = []
    ) -> [PairedMachineRow] {
        approvedDevices.map { device in
            let resolvedName = device.name ?? unnamedMachineTitle
            let keyFingerprintLine = "Key \(ApprovedDeviceDisplayName.hex(of: device.publicKey))"
            if let armed = arming.devices.first(where: { $0.devicePublicKey == device.publicKey }) {
                let sharedDisplayLabels = offeredDisplayLabels(activeDisplays: activeDisplays)
                let sharedDisplaysLine = sharedDisplaysLine(labels: sharedDisplayLabels)
                let notOfferedReason = sharedDisplaysLine == nil && !activeDisplays.isEmpty
                    ? noShareableDisplayNotice
                    : nil
                return PairedMachineRow(
                    devicePublicKey: device.publicKey,
                    deviceName: resolvedName,
                    keyFingerprintLine: keyFingerprintLine,
                    isSharingRealScreen: true,
                    sharedDisplaysLine: sharedDisplaysLine,
                    sharedDisplayLabels: sharedDisplayLabels,
                    notOfferedReason: notOfferedReason,
                    asksWhenInUse: armed.asksWhenSomeoneIsUsingThisMachine
                )
            }
            return PairedMachineRow(
                devicePublicKey: device.publicKey,
                deviceName: resolvedName,
                keyFingerprintLine: keyFingerprintLine,
                isSharingRealScreen: false
            )
        }
    }

    /// "May share Built-in Display." for one, "May share Built-in Display
    /// and External Display." for two, an Oxford-style list for three or more.
    /// `nil` when this machine has no display an armed machine could be handed
    /// right now -- an asleep, mirrored, or Sensorium-created display is
    /// never actually shareable, so it is left out here exactly as
    /// `offerHostScreenList` leaves it out. An empty sentence is worse than
    /// no sentence.
    private static func sharedDisplaysLine(labels: [String]) -> String? {
        labels.isEmpty ? nil : "May share \(oxfordList(labels))."
    }

    /// The labels of the displays an armed machine could be handed right
    /// now, told apart where two collide; empty when there are none.
    private static func offeredDisplayLabels(activeDisplays: [DisplaySnapshot]) -> [String] {
        let matched = HostScreenOfferEligibility.offerable(from: activeDisplays)
        guard !matched.isEmpty else { return [] }
        return disambiguatedLabels(for: matched, mainDisplay: activeDisplays.first { $0.main })
    }

    /// A caller with a full list of displays to offer at once -- the wire's
    /// `hostScreenList` entries and this machine's own arming rows -- so
    /// two displays that would otherwise print the same label can be told
    /// apart. See `disambiguatedLabels(for:mainDisplay:)`.
    public static func displayLabels(for displays: [DisplaySnapshot]) -> [String] {
        disambiguatedLabels(for: displays, mainDisplay: displays.first { $0.main })
    }

    /// `displayLabel(for:)` names one display alone; two can still collide
    /// within the list actually being offered. A display macOS named
    /// (`DisplaySnapshot.name`) that collides with another of the same name
    /// (two monitors of the same model) is told apart by offer order --
    /// the first keeps the plain name, the second reads "(2)", the third
    /// "(3)", and so on -- never by a physical detail like size or position,
    /// since a name collision means those may well be identical too. A
    /// display with no name that falls back to its kind ("External
    /// Display") is told apart by physical detail instead, tried in order: pixel
    /// size ("External Display (3840\u{00d7}2160)"), then where the display
    /// sits relative to `mainDisplay` ("External Display (left)"), and only
    /// when both of those also tie, the display's own id -- never guessed
    /// at, since an id is at least always distinct. A label nothing else in
    /// `displays` shares keeps the plain label.
    private static func disambiguatedLabels(for displays: [DisplaySnapshot], mainDisplay: DisplaySnapshot?) -> [String] {
        let baseLabels = displays.map(displayLabel(for:))
        var countsByLabel: [String: Int] = [:]
        for label in baseLabels { countsByLabel[label, default: 0] += 1 }
        guard countsByLabel.values.contains(where: { $0 > 1 }) else { return baseLabels }
        var ordinalsSeenByLabel: [String: Int] = [:]
        return zip(displays, baseLabels).map { display, label in
            guard countsByLabel[label, default: 0] > 1 else { return label }
            if display.name != nil {
                ordinalsSeenByLabel[label, default: 0] += 1
                let ordinal = ordinalsSeenByLabel[label]!
                return ordinal == 1 ? label : qualifiedDisplayLabel(label, by: "\(ordinal)")
            }
            let group = zip(displays, baseLabels).filter { $0.1 == label }.map { $0.0 }
            return qualifiedDisplayLabel(label, by: disambiguator(for: display, in: group, mainDisplay: mainDisplay))
        }
    }

    /// The one form a display label takes when it must be told apart from
    /// another: the label, then the qualifier in parentheses, as in
    /// "External Display (left)". Everything that composes such a label,
    /// here and in the preview renders, goes through this.
    public static func qualifiedDisplayLabel(_ label: String, by qualifier: String) -> String {
        "\(label) (\(qualifier))"
    }

    private static func disambiguator(for display: DisplaySnapshot, in group: [DisplaySnapshot], mainDisplay: DisplaySnapshot?) -> String {
        let sizeLabels = group.map(pixelSizeLabel(for:))
        if Set(sizeLabels).count == group.count {
            return pixelSizeLabel(for: display)
        }
        if let mainDisplay {
            let positionLabels = group.map { positionLabel(for: $0, relativeTo: mainDisplay) }
            if positionLabels.allSatisfy({ $0 != nil }), Set(positionLabels.compactMap { $0 }).count == group.count {
                return positionLabel(for: display, relativeTo: mainDisplay)!
            }
        }
        return "\(display.id)"
    }

    private static func pixelSizeLabel(for display: DisplaySnapshot) -> String {
        "\(display.modePixelWidth)\u{00d7}\(display.modePixelHeight)"
    }

    /// `nil` for `mainDisplay` itself (no direction relative to itself) and
    /// for a display whose bounds sit exactly on `mainDisplay`'s own centre
    /// -- both cases where a caller must fall back to something else rather
    /// than print a meaningless direction.
    private static func positionLabel(for display: DisplaySnapshot, relativeTo mainDisplay: DisplaySnapshot) -> String? {
        guard display.id != mainDisplay.id else { return nil }
        let dx = display.bounds.midX - mainDisplay.bounds.midX
        let dy = display.bounds.midY - mainDisplay.bounds.midY
        guard dx != 0 || dy != 0 else { return nil }
        if abs(dx) >= abs(dy) {
            return dx < 0 ? "left" : "right"
        }
        return dy < 0 ? "above" : "below"
    }

    private static func oxfordList(_ items: [String]) -> String {
        switch items.count {
        case 0:
            return ""
        case 1:
            return items[0]
        case 2:
            return "\(items[0]) and \(items[1])"
        default:
            return items.dropLast().joined(separator: ", ") + ", and \(items[items.count - 1])"
        }
    }

    /// An armed machine with nothing to hand it: this machine has displays, but
    /// every one of them is offline, asleep, mirroring another, or a canvas
    /// Sensorium created. Nothing about the machine's own arming is wrong,
    /// so this never reads as a permission problem.
    public static let noShareableDisplayNotice =
        "No display on this machine can be shared right now."

    /// The words `hostScreenList`'s own `label` field already uses --
    /// shared so a caller that names the same display later (the session
    /// log, the badge) says exactly the same thing rather than deriving it
    /// a second time. macOS's own name for the display (`DisplaySnapshot.name`)
    /// is used when it has one, so two external monitors of different
    /// models read as themselves rather than both reading "External
    /// Display"; a display with no name falls back to its kind. Two
    /// displays sharing the same name are told apart by `displayLabels(for:)`,
    /// not here -- this function alone has no sibling displays to compare
    /// against.
    public static func displayLabel(for display: DisplaySnapshot) -> String {
        // The placeholder it stands in for has no name, so it reads as the
        // placeholder does rather than by the name it was created with.
        if SharpScreen.isSharpScreen(display) {
            return "External Display"
        }
        return display.name ?? (display.builtin ? "Built-in Display" : "External Display")
    }
}
