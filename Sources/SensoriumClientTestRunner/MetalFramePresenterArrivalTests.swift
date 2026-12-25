#if canImport(AppKit)
import AppKit
import CoreVideo
import Foundation
import MetalKit
import SensoriumClient
import SensoriumCore

/// While the person is interacting, a frame is drawn the moment it arrives
/// instead of at the next refresh, which would add up to one refresh between
/// their action and seeing it. Only one frame is ever on its way to the screen
/// that way: another arriving behind it waits for the refresh, where the
/// pacer's own rules decide which one is shown and what the rest cost. Real
/// Metal device and MTKView, offscreen, with `draw(in:)` standing in for the
/// display link.
@MainActor
func testMetalFramePresenterDrawsAFrameAsItArrivesWhileInteracting() async {
    guard MTLCreateSystemDefaultDevice() != nil else {
        print("PASS: no Metal device available in this environment; drawing on arrival not exercised")
        return
    }
    let view = MTKView(frame: NSRect(x: 0, y: 0, width: 64, height: 40))
    let drops = ViewerFrameDropCounter()
    guard let presenter = try? MetalFramePresenter(view: view, drops: drops) else {
        print("FAIL: could not construct MetalFramePresenter against a real Metal device")
        Foundation.exit(1)
    }
    let activity = ViewerInputActivity()
    presenter.inputActivity = activity
    let recorder = PresentedFrameRecorder()
    presenter.onFramePresented = { timing, presentedAtNanoseconds in
        recorder.record(capturedAt: timing.hostCapturedAtNanoseconds, presentedAt: presentedAtNanoseconds)
    }
    let start = MonotonicClock.nowNanoseconds()
    activity.recordInput(atNanoseconds: start)

    presenter.present(makeArrivingFrame(capturedAtNanoseconds: start))
    expect(
        recorder.presented.map(\.capturedAt) == [start],
        "a frame arriving while the person interacts is drawn as it arrives, got \(recorder.presented.map(\.capturedAt))"
    )
    presenter.draw(in: view)
    expect(recorder.presented.count == 1, "and the refresh after it draws it no second time")

    // The first one is still on its way to the screen: nothing has awaited
    // since it was drawn, so its report of being shown has not been heard.
    presenter.present(makeArrivingFrame(capturedAtNanoseconds: start + 1))
    presenter.present(makeArrivingFrame(capturedAtNanoseconds: start + 2))
    expect(
        recorder.presented.count == 1,
        "frames arriving behind one still on its way wait for the refresh, got \(recorder.presented.count) drawn"
    )
    presenter.draw(in: view)
    expect(
        recorder.presented.map(\.capturedAt) == [start, start + 2],
        "the refresh draws the newest of them, got \(recorder.presented.map(\.capturedAt))"
    )
    expect(
        drops.droppedBeforePresent == 1 && drops.supersededOnTime == 1,
        "and the one it replaced is counted as superseded on time, got \(drops.droppedBeforePresent) dropped,"
            + " \(drops.supersededOnTime) on time"
    )

    // Once both are reported shown, the next arrival is drawn at once again.
    let deadline = MonotonicClock.nowNanoseconds() + 2_000_000_000
    var capture = start + 3
    while recorder.presented.count < 3, MonotonicClock.nowNanoseconds() < deadline {
        try? await Task.sleep(for: .milliseconds(10))
        activity.recordInput(atNanoseconds: MonotonicClock.nowNanoseconds())
        presenter.present(makeArrivingFrame(capturedAtNanoseconds: capture))
        capture += 1
    }
    expect(
        recorder.presented.count == 3,
        "a frame arriving after the ones before it reached the screen is drawn as it arrives,"
            + " got \(recorder.presented.count) drawn"
    )
    print("PASS: while interacting, a frame is drawn as it arrives, one at a time, and the rest wait for the refresh")
}

/// With nobody interacting, arriving is not drawing: the frame waits for the
/// refresh its due time falls on, exactly as before.
@MainActor
func testMetalFramePresenterLeavesAFrameForTheRefreshWhenNobodyIsInteracting() async {
    guard MTLCreateSystemDefaultDevice() != nil else {
        print("PASS: no Metal device available in this environment; paced drawing not exercised")
        return
    }
    let view = MTKView(frame: NSRect(x: 0, y: 0, width: 64, height: 40))
    guard let presenter = try? MetalFramePresenter(view: view) else {
        print("FAIL: could not construct MetalFramePresenter against a real Metal device")
        Foundation.exit(1)
    }
    presenter.inputActivity = ViewerInputActivity()
    let recorder = PresentedFrameRecorder()
    presenter.onFramePresented = { timing, presentedAtNanoseconds in
        recorder.record(capturedAt: timing.hostCapturedAtNanoseconds, presentedAt: presentedAtNanoseconds)
    }
    let capture = MonotonicClock.nowNanoseconds()
    presenter.present(makeArrivingFrame(capturedAtNanoseconds: capture))
    expect(recorder.presented.isEmpty, "with nobody interacting, a frame is not drawn as it arrives")
    // Held for a frame interval past its arrival, so the refreshes that come
    // before then draw nothing.
    let deadline = MonotonicClock.nowNanoseconds() + 2_000_000_000
    while recorder.presented.isEmpty, MonotonicClock.nowNanoseconds() < deadline {
        presenter.draw(in: view)
        try? await Task.sleep(for: .milliseconds(2))
    }
    expect(
        recorder.presented.map(\.capturedAt) == [capture],
        "it is drawn on a refresh instead, got \(recorder.presented.map(\.capturedAt))"
    )
    print("PASS: with nobody interacting, an arriving frame waits for the refresh")
}

private func makeArrivingFrame(capturedAtNanoseconds: Int64) -> DecodedFrame {
    DecodedFrame(
        pixelBuffer: makeTestPixelBuffer(),
        timing: FrameTiming(
            hostCapturedAtNanoseconds: capturedAtNanoseconds,
            receivedAtNanoseconds: capturedAtNanoseconds,
            decodedAtNanoseconds: capturedAtNanoseconds
        )
    )
}
#endif
