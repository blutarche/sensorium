import Foundation
import SensoriumClient

/// A frame admitted while the person is interacting is drawn at once, but only
/// while nothing drawn before it is still waiting for the screen. Otherwise it
/// waits for the next refresh, as every frame does when nobody is interacting.
func testArrivalPresentationGateTests() {
    var gate = ArrivalPresentationGate()
    expect(
        !gate.allowsPresentOnArrival(interacting: false),
        "with nobody interacting, a frame waits for its refresh"
    )
    expect(
        gate.allowsPresentOnArrival(interacting: true),
        "while interacting, with nothing on its way to the screen, a frame is drawn as it arrives"
    )

    gate.recordCommitted()
    expect(
        !gate.allowsPresentOnArrival(interacting: true),
        "a frame arriving while the last one drawn is still on its way waits for the refresh rather than queueing behind it"
    )
    gate.recordShown()
    expect(
        gate.allowsPresentOnArrival(interacting: true),
        "once that frame is on screen, the next one is drawn as it arrives again"
    )

    gate.recordCommitted()
    gate.recordCommitted()
    gate.recordShown()
    expect(
        !gate.allowsPresentOnArrival(interacting: true),
        "with two on their way and one shown, the other still holds the next frame back"
    )
    gate.recordShown()
    expect(gate.allowsPresentOnArrival(interacting: true), "and with both shown, it is let through")

    gate.recordShown()
    gate.recordCommitted()
    expect(
        !gate.allowsPresentOnArrival(interacting: true),
        "a report of a picture shown that was never counted cannot open the gate for a later one"
    )
    print("PASS: a frame is drawn as it arrives only while interacting and with nothing still on its way to the screen")
}
