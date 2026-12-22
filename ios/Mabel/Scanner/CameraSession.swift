import AVFoundation
import CoreGraphics
import CoreImage
import Observation

/// The frame that passed, exactly as the preview showed it, and the cover found in it.
struct FrozenFrame: @unchecked Sendable {
    let image: CGImage
    let cover: DetectedCover
}

/// The live camera: shows a preview, looks for a cover in the background, and freezes by itself when it has one.
/// On the simulator, which has no camera, it starts and simply never finds anything.
@MainActor @Observable
final class CameraSession {
    enum Permission: Sendable { case notAsked, allowed, refused }

    private(set) var permission: Permission
    private(set) var liveCover: DetectedCover?
    /// The size of the frames `liveCover` is measured in.
    private(set) var frameSize = CGSize(width: 1440, height: 1920)
    private(set) var frozen: FrozenFrame?
    /// Goes up by one each time a frame freezes.
    private(set) var frozenAt = 0
    #if DEBUG
    @ObservationIgnored private(set) var framesSeen = 0
    var slowestLook: Duration { camera.slowestLook }
    #endif

    @ObservationIgnored fileprivate let camera = Camera()
    /// Answers from before the latest start() or stop() are ignored.
    @ObservationIgnored private var run = 0

    init() { permission = Self.currentPermission }

    /// Starts looking, or looks again after a freeze. Asks for the camera the first time.
    func start() {
        run += 1
        let run = run
        frozen = nil; liveCover = nil
        permission = Self.currentPermission
        switch permission {
        case .allowed: begin(run)
        case .refused: break
        case .notAsked:
            Task {
                let allowed = await AVCaptureDevice.requestAccess(for: .video)
                permission = allowed ? .allowed : .refused
                if allowed, run == self.run { begin(run) }
            }
        }
    }

    func stop() {
        run += 1
        liveCover = nil
        camera.stop()
    }

    private func begin(_ run: Int) {
        camera.start { [weak self] sighting in
            Task { @MainActor in self?.see(sighting, from: run) }
        }
    }

    private func see(_ sighting: Camera.Sighting, from run: Int) {
        guard run == self.run, frozen == nil else { return }
        #if DEBUG
        framesSeen += 1
        #endif
        frameSize = sighting.size
        liveCover = sighting.cover
        if let frozen = sighting.frozen {
            self.frozen = frozen
            frozenAt += 1
        }
    }

    private static var currentPermission: Permission {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .allowed
        case .notDetermined: .notAsked
        default: .refused
        }
    }
}

extension CameraSession {
    var captureSession: AVCaptureSession { camera.session }
}

/// The part that lives off the main thread. Everything mutable is touched only on `queue`.
private final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    struct Sighting: Sendable {
        var size: CGSize
        var cover: DetectedCover?
        var frozen: FrozenFrame?
    }

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "mabel.camera", qos: .userInitiated)
    private var isReady = false
    private var gate = FreezeGate()
    private var report: (@Sendable (Sighting) -> Void)?
    #if DEBUG
    /// Only ever read to print it, so a stale value does no harm.
    nonisolated(unsafe) var slowestLook = Duration.zero
    private lazy var recorder = LookRecorder()
    #endif

    func start(report: @escaping @Sendable (Sighting) -> Void) {
        queue.async { [self] in
            gate.reset()
            self.report = report
            if !isReady { isReady = setUp() }
            if isReady, !session.isRunning { session.startRunning() }
        }
    }

    func stop() {
        queue.async { [self] in
            report = nil
            if session.isRunning { session.stopRunning() }
        }
    }

    private func setUp() -> Bool {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        let output = AVCaptureVideoDataOutput()
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        guard session.canAddInput(input), session.canAddOutput(output) else { return false }
        session.addInput(input)
        session.addOutput(output)
        choose4by3(device)
        output.alwaysDiscardsLateVideoFrames = true
        // Asking for a kind of picture the camera can't give stops the app, so ask only if it's on offer. `copy` reads the rest.
        if output.availableVideoPixelFormatTypes.contains(kCVPixelFormatType_32BGRA) {
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        }
        output.setSampleBufferDelegate(self, queue: queue)
        if let connection = output.connection(with: .video) {
            if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
            // Stabilising crops the frame, and then it would no longer match the preview.
            if connection.isVideoStabilizationSupported { connection.preferredVideoStabilizationMode = .off }
        }
        return true
    }

    /// Picks one 4:3 format for the whole session. The preview and the frames then share a field of view, which presets
    /// don't promise. 1440 px across is plenty to read a cover and quick enough to look through.
    /// Only the ordinary 8-bit formats count: newer iPhones also list film and HDR ones that can't be turned into plain pictures.
    private func choose4by3(_ device: AVCaptureDevice) {
        func area(_ format: AVCaptureDevice.Format) -> CMVideoDimensions { CMVideoFormatDescriptionGetDimensions(format.formatDescription) }
        let plain = [kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange]
        let formats = device.formats.filter {
            let size = area($0)
            return plain.contains($0.formatDescription.mediaSubType.rawValue) && size.width * 3 == size.height * 4 && size.width >= 1440 && $0.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 30 }
        }
        guard let format = formats.min(by: { abs(area($0).width - 1920) < abs(area($1).width - 1920) }) else {
            if session.canSetSessionPreset(.photo) { session.sessionPreset = .photo }
            return
        }
        session.sessionPreset = .inputPriority
        guard (try? device.lockForConfiguration()) != nil else { return }
        defer { device.unlockForConfiguration() }
        device.activeFormat = format
        device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 30)
        device.activeVideoMaxFrameDuration = .invalid
        if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
        if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
    }

    // The next frame waits for this to return, and late ones are dropped, so detection sets its own pace.
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let report, !gate.hasFired, let buffer = sampleBuffer.imageBuffer, let image = Self.copy(buffer) else { return }
        let size = CGSize(width: image.width, height: image.height)
        #if DEBUG
        let began = ContinuousClock.now
        defer { slowestLook = max(slowestLook, .now - began) }
        #endif
        let cover = CoverDetector.detectLive(in: image)
        var sighting = Sighting(size: size, cover: cover, frozen: nil)
        if gate.observe(cover, frame: size, at: sampleBuffer.presentationTimeStamp.seconds), let cover {
            let final = CoverDetector.refined(cover, in: image)
            sighting.cover = final
            sighting.frozen = FrozenFrame(image: image, cover: final)
        }
        #if DEBUG
        recorder?.add(image, cover, good: cover.map { FreezeGate.isGood($0, in: size) } ?? false, fired: sighting.frozen != nil,
                      took: .now - began, at: sampleBuffer.presentationTimeStamp.seconds)
        #endif
        report(sighting)
    }

    private static let converter = CIContext()

    /// A copy, because holding on to the camera's own buffers starves it of frames.
    private static func copy(_ buffer: CVPixelBuffer) -> CGImage? {
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA else {
            let picture = CIImage(cvPixelBuffer: buffer)
            return converter.createCGImage(picture, from: picture.extent, format: .BGRA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
        }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer), height = CVPixelBufferGetHeight(buffer)
        guard let provider = CGDataProvider(data: Data(bytes: base, count: rowBytes * height) as CFData) else { return nil }
        return CGImage(width: CVPixelBufferGetWidth(buffer), height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rowBytes,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
