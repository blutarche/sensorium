/// Whether a frame admitted while the person is interacting may be drawn the
/// moment it arrives, rather than at the next display refresh.
///
/// Waiting for the refresh adds up to one refresh of delay between an action
/// and seeing it, for nothing: while the person is interacting the pacer makes
/// every frame due at once anyway (see `PresentationPacer`). Drawing on arrival
/// removes that wait, but only while the screen has room for the picture. With
/// vertical sync on, a picture handed over while an earlier one is still on its
/// way to the screen does not replace it. It queues behind it and is shown a
/// refresh later, so a second early draw would add delay instead of removing
/// it, and would hold on to one more of the layer's few drawables.
///
/// So a frame is drawn on arrival only while every picture drawn before it has
/// been reported shown. Any other frame waits for the refresh, where the pacer
/// takes the newest one waiting and counts the rest as superseded.
///
/// Pure and nonisolated: the presenter reports what it committed and what the
/// screen showed, and asks before each early draw.
public struct ArrivalPresentationGate: Sendable {
    /// Pictures handed to the screen and not yet reported shown.
    private var onTheirWay = 0

    public init() {}

    public func allowsPresentOnArrival(interacting: Bool) -> Bool {
        interacting && onTheirWay == 0
    }

    /// One picture handed to the screen, whether drawn on arrival or at a
    /// refresh.
    public mutating func recordCommitted() {
        onTheirWay += 1
    }

    /// The screen reported one picture shown, or given up without being shown.
    public mutating func recordShown() {
        onTheirWay = max(0, onTheirWay - 1)
    }
}
