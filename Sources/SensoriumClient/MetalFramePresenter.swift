#if canImport(Metal)
import AppKit
import CoreVideo
import Metal
import MetalKit
import SensoriumCore
import simd

extension MetalFramePresenter: CanvasFramePresenting {}

/// Draws one surface's decoded frames onto its Metal view, on the screen's own
/// refresh and at the pace `PresentationPacer` decides.
///
/// The screen asks for a picture on every refresh, and each of those asks takes
/// the newest frame that is due. A refresh with nothing due draws nothing at
/// all, which both leaves the last picture on screen and spends no GPU time
/// re-encoding a picture that has not changed.
///
/// While the person is interacting, a frame is drawn the moment it arrives
/// instead, when `ArrivalPresentationGate` says the screen has room for it,
/// and the refresh only picks up the frames that arrived while it had none.
///
/// A frame reaches the screen as one textured quad: the decoded pixel buffer is
/// wrapped as a Metal texture without a copy, and any colour conversion happens
/// in the fragment shader. The letterbox is the clear colour of the render
/// pass rather than a picture drawn underneath.
@MainActor
public final class MetalFramePresenter: NSObject, MTKViewDelegate {
    private let view: MTKView
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let library: MTLLibrary
    private let textureCache: CVMetalTextureCache
    private let sampler: MTLSamplerState
    /// Built on first use and kept: one per combination of destination format
    /// and source layout, of which a session uses exactly one.
    private var pipelines: [PipelineKey: MTLRenderPipelineState] = [:]
    /// Frames superseded while they waited for their turn on screen. Counted
    /// in the same place as every other frame this viewer gave up.
    private let drops: ViewerFrameDropCounter?
    /// Every draw callback, and the ones that had a frame waiting and ended
    /// without showing it, by the reason.
    private let draws: ViewerDrawCounter?
    private var pacer = PresentationPacer()
    private var arrivalGate = ArrivalPresentationGate()
    /// The session's input stamp, which tells the pacer the person is
    /// interacting. Set again when a window is pointed at a new session.
    public var inputActivity: ViewerInputActivity?
    private var latestFrame: CVPixelBuffer?
    private var latestTiming: FrameTiming?
    /// When the frame in `latestFrame` was due on screen, which is what its
    /// completion sample is measured from.
    private var dueAtNanoseconds: Int64?
    /// Whether `latestFrame` is a picture no draw has put on screen yet.
    private var hasUndrawnFrame = false
    /// A frame the GPU refused to take leaves the screen blank, which is worth
    /// one line in the log and not one line per refresh.
    private var hasReportedRenderFailure = false
    /// Called on the main actor with each frame this presenter really drew and
    /// the moment it drew it. A frame superseded while it waited never reaches
    /// this, so what the session measures as presented is what a person
    /// actually saw.
    public var onFramePresented: ((FrameTiming, Int64) -> Void)?
    /// How long a frame takes from the moment it was due on screen to the GPU
    /// signalling its drawable is genuinely there. Measured from the due time
    /// rather than from `present(_:)`, so the hold this viewer adds on purpose
    /// is reported as the hold and never as the GPU being slow. Bounded the
    /// same way every other stage's `LatencySamples` is.
    public private(set) var completionLatency = LatencySamples()

    public init(
        view: MTKView,
        device: MTLDevice? = MTLCreateSystemDefaultDevice(),
        drops: ViewerFrameDropCounter? = nil,
        draws: ViewerDrawCounter? = nil
    ) throws {
        guard let device, let commandQueue = device.makeCommandQueue() else {
            throw MetalFramePresenterError.deviceUnavailable
        }
        self.view = view
        self.device = device
        self.commandQueue = commandQueue
        self.drops = drops
        self.draws = draws
        // The package has no compiled Metal library: the command line tools
        // carry no shader compiler, so the shaders are compiled here from
        // source, once per presenter.
        library = try device.makeLibrary(source: MetalFramePresenter.shaderSource, options: nil)
        var cache: CVMetalTextureCache?
        guard CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &cache) == kCVReturnSuccess,
              let cache else {
            throw MetalFramePresenterError.textureCacheUnavailable
        }
        textureCache = cache
        let samplerDescriptor = MTLSamplerDescriptor()
        samplerDescriptor.minFilter = .linear
        samplerDescriptor.magFilter = .linear
        samplerDescriptor.sAddressMode = .clampToEdge
        samplerDescriptor.tAddressMode = .clampToEdge
        guard let sampler = device.makeSamplerState(descriptor: samplerDescriptor) else {
            throw MetalFramePresenterError.samplerUnavailable
        }
        self.sampler = sampler
        super.init()
        view.device = device
        view.framebufferOnly = true
        view.delegate = self
        // The view runs its own display link rather than being told to redraw
        // by each arriving frame: which frame belongs on this refresh is a
        // decision the pacer makes on the refresh itself.
        view.enableSetNeedsDisplay = false
        view.isPaused = false
        updatePreferredFramesPerSecond()
    }

    /// How far past its capture time each frame is currently being held, for
    /// the session panel to show.
    public var holdNanoseconds: Int64 {
        pacer.holdNanoseconds
    }

    /// Takes one decoded frame. While the person is interacting it is drawn
    /// here and now if the screen has room for it; otherwise it waits until
    /// the refresh its due time falls on.
    public func present(_ frame: DecodedFrame) {
        // Admitted first and counted second: an optional chain skips its own
        // argument, so a presenter with no counter attached would admit
        // nothing at all.
        let now = MonotonicClock.nowNanoseconds()
        let interacting = inputActivity?.isInteracting(nowNanoseconds: now) ?? false
        let superseded = pacer.admit(frame, nowNanoseconds: now, interacting: interacting)
        drops?.recordDroppedBeforePresent(superseded)
        updatePreferredFramesPerSecond()
        // A frame a refresh already took and could not draw is left to the
        // refresh: taking the pacer's next frame here would replace it
        // without counting it.
        guard !hasUndrawnFrame, arrivalGate.allowsPresentOnArrival(interacting: interacting) else {
            return
        }
        // The drawable comes first, so a frame that finds none stays in the
        // pacer, where the refresh takes it with the rest. The gate has just
        // said no earlier picture is still on its way, which leaves the layer
        // a free drawable and keeps this call from waiting for one.
        guard let layer = view.layer as? CAMetalLayer, let drawable = layer.nextDrawable() else {
            return
        }
        guard takeDueFrame(nowNanoseconds: now, interacting: interacting) else {
            return
        }
        _ = drawLatestFrame(into: drawable)
    }

    /// Gives up every frame still waiting and forgets what this session taught
    /// the pacer about the link. The picture already on screen stays: a session
    /// that ended leaves what a person was looking at in front of them.
    public func discardPendingFrames() {
        pacer.reset()
    }

    /// Draws one frame into a texture of the caller's choosing and returns once
    /// the GPU has finished, which is what makes the drawing path measurable
    /// and testable away from a screen. The refresh path does the same work
    /// without waiting.
    public func render(_ pixelBuffer: CVPixelBuffer, into texture: MTLTexture) throws {
        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            throw MetalFramePresenterError.commandBufferUnavailable
        }
        guard try encodeFrame(pixelBuffer, into: texture, commandBuffer: commandBuffer) else {
            return
        }
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
    }

    public func draw(in view: MTKView) {
        draws?.recordDraw()
        let now = MonotonicClock.nowNanoseconds()
        takeDueFrame(
            nowNanoseconds: now,
            interacting: inputActivity?.isInteracting(nowNanoseconds: now) ?? false
        )
        // Nothing new is due, so the drawable already holds the right picture.
        // The frame is kept rather than released for the same reason: a
        // session that has stopped decoding is deliberately showing its last
        // picture, and the drawables rotate underneath it.
        guard hasUndrawnFrame, latestFrame != nil else {
            return
        }
        // A frame refused here stays waiting, so it is counted again on every
        // draw that refuses it: each is a callback that showed nothing.
        guard let drawable = view.currentDrawable else {
            draws?.recordNotShown(.noDrawable)
            return
        }
        if let reason = drawLatestFrame(into: drawable) {
            draws?.recordNotShown(reason)
        }
    }

    /// Moves the newest frame that is due out of the pacer and into
    /// `latestFrame`, counting what it supersedes. Returns whether there was
    /// one.
    @discardableResult
    private func takeDueFrame(nowNanoseconds now: Int64, interacting: Bool) -> Bool {
        guard let due = pacer.frameToPresent(
            nowNanoseconds: now,
            interacting: interacting,
            refreshIntervalNanoseconds: refreshIntervalNanoseconds
        ) else {
            return false
        }
        drops?.recordDroppedBeforePresent(due.supersededCount)
        drops?.recordSupersededOnTime(due.supersededOnTimeCount)
        latestFrame = due.frame.pixelBuffer
        latestTiming = due.frame.timing
        dueAtNanoseconds = due.dueAtNanoseconds
        hasUndrawnFrame = true
        return true
    }

    /// Draws `latestFrame` into `drawable` and hands it to the screen. Returns
    /// why nothing was shown, or `nil` when it was.
    private func drawLatestFrame(into drawable: CAMetalDrawable) -> ViewerDrawNotShownReason? {
        guard let pixelBuffer = latestFrame else {
            return nil
        }
        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            return .noCommandBuffer
        }
        let dueAt = dueAtNanoseconds
        do {
            guard try encodeFrame(pixelBuffer, into: drawable.texture, commandBuffer: commandBuffer) else {
                return .emptyDestination
            }
        } catch {
            reportRenderFailure(error)
            // Given up rather than kept: a frame the GPU refused once it will
            // refuse on every refresh after it, and holding on to it would
            // keep the frames behind it off the screen as well.
            drops?.recordDroppedBeforePresent(1)
            latestFrame = nil
            latestTiming = nil
            hasUndrawnFrame = false
            return .renderFailure
        }
        // Called for a drawable the screen dropped as well as for one it
        // showed, so the gate never waits on a picture that will not arrive.
        drawable.addPresentedHandler { [weak self] _ in
            Task { @MainActor in
                self?.arrivalGate.recordShown()
            }
        }
        arrivalGate.recordCommitted()
        commandBuffer.present(drawable)
        // Fires once the GPU has actually finished this work, on a Metal
        // dispatch queue rather than the main actor -- the clock read
        // happens right there so the sample is not skewed by the hop back,
        // and only the resulting number, a plain Int64, needs to cross.
        commandBuffer.addCompletedHandler { [weak self] _ in
            guard let dueAt else { return }
            let completedAt = MonotonicClock.nowNanoseconds()
            Task { @MainActor in
                self?.completionLatency.record(nanoseconds: completedAt - dueAt)
            }
        }
        commandBuffer.commit()
        hasUndrawnFrame = false
        if let latestTiming {
            onFramePresented?(latestTiming, MonotonicClock.nowNanoseconds())
        }
        return nil
    }

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    /// One refresh of the display link this view runs, which is what the pacer
    /// measures how long a superseded frame was due against.
    private var refreshIntervalNanoseconds: Int64 {
        let framesPerSecond = view.preferredFramesPerSecond
        guard framesPerSecond > 0 else { return PresentationPacer.defaultFrameIntervalNanoseconds }
        return 1_000_000_000 / Int64(framesPerSecond)
    }

    /// Encodes the aspect-fitted quad for one frame. Returns false when the
    /// destination leaves no room to draw into, in which case nothing was
    /// encoded and the command buffer is still empty.
    private func encodeFrame(
        _ pixelBuffer: CVPixelBuffer,
        into texture: MTLTexture,
        commandBuffer: MTLCommandBuffer
    ) throws -> Bool {
        let sourceWidth = Double(CVPixelBufferGetWidth(pixelBuffer))
        let sourceHeight = Double(CVPixelBufferGetHeight(pixelBuffer))
        let videoRect = CanvasPresentationLayout.drawingRect(
            fittedRect: CanvasPresentationLayout.videoRect(
                sourceWidth: sourceWidth,
                sourceHeight: sourceHeight,
                viewportWidth: Double(texture.width),
                viewportHeight: Double(texture.height)
            ),
            frameWidth: sourceWidth,
            frameHeight: sourceHeight
        )
        guard videoRect.width > 0, videoRect.height > 0 else {
            return false
        }
        // Releases the wrappers whose frames the GPU has finished with. The
        // textures themselves are the decoder's buffers, never copies.
        CVMetalTextureCacheFlush(textureCache, 0)
        let source = try FrameTextures(pixelBuffer: pixelBuffer, cache: textureCache)
        let pipeline = try pipelineState(for: texture.pixelFormat, layout: source.layout)
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = texture
        descriptor.colorAttachments[0].loadAction = .clear
        descriptor.colorAttachments[0].storeAction = .store
        // The bars beside or above the picture, drawn by clearing rather than
        // by compositing the frame over a black picture.
        descriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            throw MetalFramePresenterError.commandBufferUnavailable
        }
        var placement = QuadPlacement(
            videoRect: videoRect,
            destinationWidth: Double(texture.width),
            destinationHeight: Double(texture.height)
        )
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBytes(&placement, length: MemoryLayout<QuadPlacement>.stride, index: 0)
        encoder.setFragmentSamplerState(sampler, index: 0)
        var sampling = FrameSampling(
            videoRect: videoRect,
            textureWidth: source.textures[0].width,
            textureHeight: source.textures[0].height
        )
        encoder.setFragmentBytes(&sampling, length: MemoryLayout<FrameSampling>.stride, index: 1)
        for (index, plane) in source.textures.enumerated() {
            encoder.setFragmentTexture(plane, index: index)
        }
        if var conversion = source.colorConversion {
            encoder.setFragmentBytes(&conversion, length: MemoryLayout<ColorConversion>.stride, index: 0)
        }
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
        // The wrappers have to outlive the work that reads them.
        commandBuffer.addCompletedHandler { _ in
            withExtendedLifetime(source) {}
        }
        return true
    }

    private func pipelineState(
        for destinationFormat: MTLPixelFormat,
        layout: FrameTextures.Layout
    ) throws -> MTLRenderPipelineState {
        let key = PipelineKey(destinationFormat: destinationFormat, layout: layout)
        if let existing = pipelines[key] {
            return existing
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "sensoriumFrameVertex")
        descriptor.fragmentFunction = library.makeFunction(name: layout.fragmentFunctionName)
        descriptor.colorAttachments[0].pixelFormat = destinationFormat
        let pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        pipelines[key] = pipeline
        return pipeline
    }

    private func reportRenderFailure(_ error: Error) {
        guard !hasReportedRenderFailure else { return }
        hasReportedRenderFailure = true
        print("Sensorium: a decoded frame could not be drawn -- \(error)")
    }

    /// Asks the display link for this screen's own refresh rate, so a frame
    /// waits for the next real refresh rather than for a rate MetalKit
    /// assumed. Re-read as frames arrive because a window can be moved to
    /// another screen mid-session.
    private func updatePreferredFramesPerSecond() {
        guard let refreshRate = view.window?.screen?.maximumFramesPerSecond
            ?? NSScreen.main?.maximumFramesPerSecond,
            refreshRate > 0,
            refreshRate != view.preferredFramesPerSecond else {
            return
        }
        view.preferredFramesPerSecond = refreshRate
    }

    private struct PipelineKey: Hashable {
        let destinationFormat: MTLPixelFormat
        let layout: FrameTextures.Layout
    }

    private static let shaderSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct QuadVertex {
        float4 position [[position]];
        float2 textureCoordinate;
    };

    struct QuadPlacement {
        float2 scale;
        float2 offset;
    };

    struct ColorConversion {
        float3x3 matrix;
        float3 offset;
    };

    struct FrameSampling {
        float2 texelSize;
        uint magnify;
    };

    // Catmull-Rom through nine bilinear fetches. Its sharper falloff keeps
    // text crisp when the picture is enlarged; the weights can go negative,
    // so callers clamp the result.
    float4 sensoriumCatmullRom(texture2d<float> source, sampler frameSampler,
                               float2 coordinate, float2 texelSize) {
        float2 position = coordinate / texelSize;
        float2 center = floor(position - 0.5) + 0.5;
        float2 f = position - center;
        float2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f));
        float2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
        float2 w2 = f * (0.5 + f * (2.0 - 1.5 * f));
        float2 w3 = f * f * (-0.5 + 0.5 * f);
        float2 w12 = w1 + w2;
        float2 near = (center - 1.0) * texelSize;
        float2 middle = (center + w2 / w12) * texelSize;
        float2 far = (center + 2.0) * texelSize;
        float4 result = float4(0.0);
        result += source.sample(frameSampler, float2(near.x, near.y)) * (w0.x * w0.y);
        result += source.sample(frameSampler, float2(middle.x, near.y)) * (w12.x * w0.y);
        result += source.sample(frameSampler, float2(far.x, near.y)) * (w3.x * w0.y);
        result += source.sample(frameSampler, float2(near.x, middle.y)) * (w0.x * w12.y);
        result += source.sample(frameSampler, float2(middle.x, middle.y)) * (w12.x * w12.y);
        result += source.sample(frameSampler, float2(far.x, middle.y)) * (w3.x * w12.y);
        result += source.sample(frameSampler, float2(near.x, far.y)) * (w0.x * w3.y);
        result += source.sample(frameSampler, float2(middle.x, far.y)) * (w12.x * w3.y);
        result += source.sample(frameSampler, float2(far.x, far.y)) * (w3.x * w3.y);
        return result;
    }

    vertex QuadVertex sensoriumFrameVertex(uint vertexID [[vertex_id]],
                                           constant QuadPlacement &placement [[buffer(0)]]) {
        float2 corner = float2(float(vertexID & 1u), float((vertexID >> 1u) & 1u));
        QuadVertex out;
        out.position = float4(corner * placement.scale + placement.offset, 0.0, 1.0);
        out.textureCoordinate = corner;
        return out;
    }

    fragment float4 sensoriumFrameFragmentPacked(QuadVertex in [[stage_in]],
                                                 texture2d<float> frame [[texture(0)]],
                                                 sampler frameSampler [[sampler(0)]],
                                                 constant FrameSampling &sampling [[buffer(1)]]) {
        float3 color = sampling.magnify != 0u
            ? sensoriumCatmullRom(frame, frameSampler, in.textureCoordinate, sampling.texelSize).rgb
            : frame.sample(frameSampler, in.textureCoordinate).rgb;
        return float4(saturate(color), 1.0);
    }

    fragment float4 sensoriumFrameFragmentBiplanar(QuadVertex in [[stage_in]],
                                                   texture2d<float> luma [[texture(0)]],
                                                   texture2d<float> chroma [[texture(1)]],
                                                   sampler frameSampler [[sampler(0)]],
                                                   constant ColorConversion &conversion [[buffer(0)]],
                                                   constant FrameSampling &sampling [[buffer(1)]]) {
        // Chroma is stored at half resolution and carries no edges worth
        // sharpening, so only luma takes the bicubic path.
        float lumaValue = sampling.magnify != 0u
            ? sensoriumCatmullRom(luma, frameSampler, in.textureCoordinate, sampling.texelSize).r
            : luma.sample(frameSampler, in.textureCoordinate).r;
        float3 encoded = float3(lumaValue,
                                chroma.sample(frameSampler, in.textureCoordinate).rg);
        return float4(saturate(conversion.matrix * (encoded - conversion.offset)), 1.0);
    }
    """
}

/// Where the quad lands in the destination, in clip space. The vertex shader
/// reads the corner it was asked for as a texture coordinate and maps it
/// through this, so no vertex buffer is ever allocated.
private struct QuadPlacement {
    var scale: SIMD2<Float>
    var offset: SIMD2<Float>

    init(videoRect: CanvasVideoRect, destinationWidth: Double, destinationHeight: Double) {
        // Clip space runs from -1 to 1 with y upwards; the rect is in pixels
        // from the top left, which is also how the frame's rows are ordered.
        scale = SIMD2(
            Float(2 * videoRect.width / destinationWidth),
            Float(-2 * videoRect.height / destinationHeight)
        )
        offset = SIMD2(
            Float(2 * videoRect.x / destinationWidth - 1),
            Float(1 - 2 * videoRect.y / destinationHeight)
        )
    }
}

/// What the fragment shader needs to choose its filter. Bicubic sampling is
/// used only when the picture is drawn larger than the texture it comes from;
/// shrinking is left to the hardware's bilinear filter.
private struct FrameSampling {
    var texelSize: SIMD2<Float>
    var magnify: UInt32

    init(videoRect: CanvasVideoRect, textureWidth: Int, textureHeight: Int) {
        texelSize = SIMD2(1 / Float(textureWidth), 1 / Float(textureHeight))
        magnify = videoRect.width > Double(textureWidth) || videoRect.height > Double(textureHeight) ? 1 : 0
    }
}

/// Turns the coded values of a frame into red, green and blue: one matrix and
/// the offset subtracted before it.
private struct ColorConversion {
    var matrix: simd_float3x3
    var offset: SIMD3<Float>

    /// `luma` scales the luma channel, `rv`, `gu`, `gv` and `bu` are the
    /// chroma terms, and the offset is what a black frame carries.
    init(luma: Float, rv: Float, gu: Float, gv: Float, bu: Float, offset: SIMD3<Float>) {
        matrix = simd_float3x3(
            SIMD3(luma, luma, luma),
            SIMD3(0, gu, bu),
            SIMD3(rv, gv, 0)
        )
        self.offset = offset
    }

    static let videoRange709 = ColorConversion(
        luma: 1.164384,
        rv: 1.792741,
        gu: -0.213249,
        gv: -0.532909,
        bu: 2.112402,
        offset: SIMD3(16.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0)
    )
    static let fullRange709 = ColorConversion(
        luma: 1,
        rv: 1.5748,
        gu: -0.187324,
        gv: -0.468124,
        bu: 1.8556,
        offset: SIMD3(0, 0.5, 0.5)
    )
    static let videoRange601 = ColorConversion(
        luma: 1.164384,
        rv: 1.596027,
        gu: -0.391762,
        gv: -0.812968,
        bu: 2.017232,
        offset: SIMD3(16.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0)
    )
    static let fullRange601 = ColorConversion(
        luma: 1,
        rv: 1.402,
        gu: -0.344136,
        gv: -0.714136,
        bu: 1.772,
        offset: SIMD3(0, 0.5, 0.5)
    )

    /// Frames coded for standard definition name the older matrix; everything
    /// else, including anything that names nothing at all, is read as the
    /// high definition one the encoders in use here produce.
    static func matching(attachmentsOf pixelBuffer: CVPixelBuffer, isFullRange: Bool) -> ColorConversion {
        let attachment = CVBufferCopyAttachment(pixelBuffer, kCVImageBufferYCbCrMatrixKey, nil)
        let isSD = (attachment as? NSString) == (kCVImageBufferYCbCrMatrix_ITU_R_601_4 as NSString)
        switch (isSD, isFullRange) {
        case (true, true): return .fullRange601
        case (true, false): return .videoRange601
        case (false, true): return .fullRange709
        case (false, false): return .videoRange709
        }
    }
}

/// The decoder's own buffer, wrapped as textures without a copy. Held until
/// the GPU has finished reading it, which is why it crosses to the thread the
/// completion handler runs on: nothing here changes after it is made, and that
/// handler only lets go of it.
private final class FrameTextures: @unchecked Sendable {
    enum Layout: Hashable {
        /// One texture carrying red, green and blue already.
        case packed
        /// Luma and chroma in two planes, converted in the shader.
        case biplanar

        var fragmentFunctionName: String {
            switch self {
            case .packed: return "sensoriumFrameFragmentPacked"
            case .biplanar: return "sensoriumFrameFragmentBiplanar"
            }
        }
    }

    let layout: Layout
    let textures: [MTLTexture]
    let colorConversion: ColorConversion?
    private let wrappers: [CVMetalTexture]

    init(pixelBuffer: CVPixelBuffer, cache: CVMetalTextureCache) throws {
        let format = CVPixelBufferGetPixelFormatType(pixelBuffer)
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        switch format {
        case kCVPixelFormatType_32BGRA:
            layout = .packed
            colorConversion = nil
            let wrapper = try FrameTextures.wrap(
                pixelBuffer: pixelBuffer,
                cache: cache,
                plane: 0,
                format: .bgra8Unorm,
                width: width,
                height: height
            )
            wrappers = [wrapper.0]
            textures = [wrapper.1]
        case kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
             kCVPixelFormatType_420YpCbCr8BiPlanarFullRange:
            layout = .biplanar
            colorConversion = ColorConversion.matching(
                attachmentsOf: pixelBuffer,
                isFullRange: format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
            )
            // Each plane is read at its own size. A frame of odd width or
            // height carries a chroma plane wider or taller than half of it,
            // and half of it would leave the last row or column out.
            let luma = try FrameTextures.wrap(
                pixelBuffer: pixelBuffer,
                cache: cache,
                plane: 0,
                format: .r8Unorm,
                width: CVPixelBufferGetWidthOfPlane(pixelBuffer, 0),
                height: CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
            )
            let chroma = try FrameTextures.wrap(
                pixelBuffer: pixelBuffer,
                cache: cache,
                plane: 1,
                format: .rg8Unorm,
                width: CVPixelBufferGetWidthOfPlane(pixelBuffer, 1),
                height: CVPixelBufferGetHeightOfPlane(pixelBuffer, 1)
            )
            wrappers = [luma.0, chroma.0]
            textures = [luma.1, chroma.1]
        default:
            throw MetalFramePresenterError.unsupportedPixelFormat(format)
        }
    }

    private static func wrap(
        pixelBuffer: CVPixelBuffer,
        cache: CVMetalTextureCache,
        plane: Int,
        format: MTLPixelFormat,
        width: Int,
        height: Int
    ) throws -> (CVMetalTexture, MTLTexture) {
        var wrapper: CVMetalTexture?
        let status = CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault,
            cache,
            pixelBuffer,
            nil,
            format,
            width,
            height,
            plane,
            &wrapper
        )
        guard status == kCVReturnSuccess,
              let wrapper,
              let texture = CVMetalTextureGetTexture(wrapper) else {
            throw MetalFramePresenterError.frameNotTexturable(status)
        }
        return (wrapper, texture)
    }
}

public enum MetalFramePresenterError: Error, Equatable {
    case deviceUnavailable
    case textureCacheUnavailable
    case samplerUnavailable
    case commandBufferUnavailable
    /// The frame could not be read by the GPU without a copy, which a frame
    /// with no IOSurface behind it cannot be.
    case frameNotTexturable(CVReturn)
    case unsupportedPixelFormat(OSType)
}
#endif
