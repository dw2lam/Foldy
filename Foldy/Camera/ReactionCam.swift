import AVFoundation
import CoreImage
import Observation
import UIKit

/// Runs the outside (back) camera while the cover screen is wanted. It has two jobs:
/// the system only presents `CameraCaptureAccessory` while the app has an active capture
/// session, and at each reveal it keeps one frame of the Reader's face for the Folder to see.
///
/// Frames live in memory only. Nothing is written to disk, and there is no photo output (so no
/// shutter sound): a video data output hands over frames and only the latest one is kept.
@Observable
final class ReactionCam {
    enum Authorization: Sendable { case unknown, authorized, denied, unavailable }

    private(set) var authorization: Authorization
    private(set) var isRunning = false

    /// User setting: allow the camera at all. Persisted under `reactionCamEnabled`, on by default.
    var isEnabledByUser: Bool {
        didSet {
            guard isEnabledByUser != oldValue else { return }
            UserDefaults.standard.set(isEnabledByUser, forKey: Self.enabledKey)
            Log.camera.info("reaction cam \(self.isEnabledByUser ? "enabled" : "disabled", privacy: .public) by user")
            if !isEnabledByUser { clearReactions() }
            reconcile()
        }
    }

    /// One face per round, keyed by round index. Memory only.
    private var reactions: [Int: UIImage] = [:]

    @ObservationIgnored private var wanted = false
    @ObservationIgnored private var requestingAccess = false
    @ObservationIgnored private var pendingCaptures: [Int: Task<Void, Never>] = [:]
    @ObservationIgnored private let rig = CaptureRig()

    static let enabledKey = "reactionCamEnabled"
    /// How long after the reveal to grab the frame, so it catches the face reacting.
    static let reactionDelay: Duration = .milliseconds(700)

    init() {
        isEnabledByUser = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
        // Cheap and silent: tell the lobby up front whether cover play can work at all.
        authorization = Self.currentAuthorization()
        rig.setRunningHandler { [weak self] running in
            Task { @MainActor [weak self] in self?.runningChanged(running) }
        }
    }

    // MARK: Public API

    /// Called whenever the game does or doesn't need the cover screen (and so the camera).
    func setWanted(_ wanted: Bool) {
        guard wanted != self.wanted else { return }
        self.wanted = wanted
        Log.camera.info("cover wanted=\(wanted)")
        reconcile()
    }

    /// Grabs the Reader's face about 0.7 s from now and files it under `round`.
    func captureReaction(round: Int) {
        guard isEnabledByUser, isRunning else {
            Log.camera.info("round \(round + 1) reaction skipped: camera not running")
            return
        }
        pendingCaptures[round]?.cancel()
        let rig = rig
        pendingCaptures[round] = Task { [weak self] in
            try? await Task.sleep(for: Self.reactionDelay)
            guard !Task.isCancelled else { return }
            let image = await rig.snapshot()
            guard !Task.isCancelled, let self else { return }
            self.pendingCaptures[round] = nil
            if let image {
                self.reactions[round] = image
                Log.camera.info("round \(round + 1) reaction captured \(Int(image.size.width))×\(Int(image.size.height))")
            } else {
                Log.camera.info("round \(round + 1) reaction skipped: no fresh frame")
            }
        }
    }

    func reaction(for round: Int) -> UIImage? { reactions[round] }

    func clearReactions() {
        for task in pendingCaptures.values { task.cancel() }
        pendingCaptures = [:]
        if !reactions.isEmpty {
            Log.camera.info("cleared \(self.reactions.count) reaction(s)")
            reactions = [:]
        }
    }

    // MARK: Lifecycle

    /// Brings the session in line with `wanted`, the user setting and permission.
    private func reconcile() {
        guard wanted, isEnabledByUser else {
            rig.stop()
            return
        }
        guard CaptureRig.hasBackCamera else {
            authorization = .unavailable
            Log.camera.notice("no back wide-angle camera on this device: cover accessory can't run, falling back to inside play")
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            authorization = .authorized
            rig.start { [weak self] reason in
                Task { @MainActor [weak self] in self?.configurationFailed(reason) }
            }
        case .notDetermined:
            guard !requestingAccess else { return }
            requestingAccess = true
            Log.camera.info("requesting camera access")
            Task { [weak self] in
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                guard let self else { return }
                self.requestingAccess = false
                Log.camera.info("camera access \(granted ? "granted" : "denied", privacy: .public)")
                self.authorization = granted ? .authorized : .denied
                self.reconcile()
            }
        case .denied, .restricted:
            authorization = .denied
            Log.camera.notice("camera access denied: cover accessory can't run, falling back to inside play")
        @unknown default:
            authorization = .denied
        }
    }

    private func runningChanged(_ running: Bool) {
        guard running != isRunning else { return }
        isRunning = running
        Log.camera.info("session \(running ? "running" : "stopped", privacy: .public)")
    }

    private func configurationFailed(_ reason: String) {
        authorization = .unavailable
        Log.camera.error("capture session setup failed: \(reason, privacy: .public)")
    }

    private static func currentAuthorization() -> Authorization {
        guard CaptureRig.hasBackCamera else { return .unavailable }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return .authorized
        case .denied, .restricted: return .denied
        default: return .unknown
        }
    }
}

// MARK: - Capture plumbing (off the main actor)

/// Owns the `AVCaptureSession`. Every touch of the session happens on `sessionQueue`, which is
/// what makes the `@unchecked Sendable` honest.
nonisolated final class CaptureRig: @unchecked Sendable {
    /// Discovery is cheap, but only do it once.
    static let hasBackCamera = backCamera() != nil

    private static func backCamera() -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
    }

    private let sessionQueue = DispatchQueue(label: "com.davidlam.Foldy.camera.session", qos: .userInitiated)
    private let frameQueue = DispatchQueue(label: "com.davidlam.Foldy.camera.frames", qos: .userInitiated)
    private let convertQueue = DispatchQueue(label: "com.davidlam.Foldy.camera.convert", qos: .userInitiated)

    private let frames: LatestFrame
    private let sink: FrameSink

    // Session queue only.
    private var session: AVCaptureSession?
    private var setupFailure: String?
    private var shouldRun = false
    private var runningHandler: (@Sendable (Bool) -> Void)?
    private var observers: [NSObjectProtocol] = []

    /// Used on the convert queue. Creating it is cheap; GPU resources come on first render.
    private let context = CIContext(options: [.cacheIntermediates: false])

    init() {
        let frames = LatestFrame()
        self.frames = frames
        self.sink = FrameSink(frames: frames)
    }

    deinit {
        for o in observers { NotificationCenter.default.removeObserver(o) }
    }

    func setRunningHandler(_ handler: @escaping @Sendable (Bool) -> Void) {
        sessionQueue.async { self.runningHandler = handler }
    }

    /// Configures the session the first time, then starts it. `failed` only fires when the
    /// session can't be built at all; running state arrives through the running handler.
    func start(failed: @escaping @Sendable (String) -> Void) {
        sessionQueue.async { [self] in
            shouldRun = true
            if session == nil, setupFailure == nil {
                setupFailure = configure()
            }
            if let setupFailure {
                failed(setupFailure)
                return
            }
            guard let session, !session.isRunning else { return }
            session.startRunning()
            reportRunning()
        }
    }

    func stop() {
        sessionQueue.async { [self] in
            shouldRun = false
            frames.clear()
            guard let session, session.isRunning else { return }
            session.stopRunning()
            reportRunning()
        }
    }

    /// The latest frame as an upright portrait image, or nil if there isn't a fresh one.
    func snapshot() async -> UIImage? {
        await withCheckedContinuation { continuation in
            convertQueue.async { [self] in
                continuation.resume(returning: makeImage())
            }
        }
    }

    // MARK: Session queue

    /// Returns a failure reason, or nil once the session is built.
    private func configure() -> String? {
        guard let device = Self.backCamera() else { return "no back wide-angle camera" }
        let input: AVCaptureDeviceInput
        do {
            input = try AVCaptureDeviceInput(device: device)
        } catch {
            return "camera input: \(error.localizedDescription)"
        }

        let session = AVCaptureSession()
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        // A reaction thumbnail, not a photo.
        session.sessionPreset = session.canSetSessionPreset(.medium) ? .medium : .low
        guard session.canAddInput(input) else { return "can't add camera input" }
        session.addInput(input)

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(sink, queue: frameQueue)
        guard session.canAddOutput(output) else { return "can't add video output" }
        session.addOutput(output)

        limitFrameRate(device, to: 15)
        observe(session)
        self.session = session
        Log.camera.info("session configured: back wide-angle, preset \(session.sessionPreset.rawValue, privacy: .public)")
        return nil
    }

    /// The camera runs for a whole match, so keep it cheap.
    private func limitFrameRate(_ device: AVCaptureDevice, to fps: Int32) {
        let supported = device.activeFormat.videoSupportedFrameRateRanges.contains {
            $0.minFrameRate <= Double(fps) && Double(fps) <= $0.maxFrameRate
        }
        guard supported else { return }
        do {
            try device.lockForConfiguration()
            device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: fps)
            device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: fps)
            device.unlockForConfiguration()
        } catch {
            Log.camera.info("frame rate left at default: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func observe(_ session: AVCaptureSession) {
        let center = NotificationCenter.default
        for name in [AVCaptureSession.didStartRunningNotification, AVCaptureSession.didStopRunningNotification] {
            observers.append(center.addObserver(forName: name, object: session, queue: nil) { [weak self] _ in
                guard let self else { return }
                self.sessionQueue.async { self.reportRunning() }
            })
        }
        observers.append(center.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: session, queue: nil) { note in
            let reason = (note.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int) ?? -1
            Log.camera.notice("session interrupted (reason \(reason))")
        })
        observers.append(center.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: session, queue: nil) { _ in
            Log.camera.info("session interruption ended")
        })
        observers.append(center.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil) { [weak self] note in
            let error = note.userInfo?[AVCaptureSessionErrorKey] as? NSError
            Log.camera.error("session runtime error: \(error?.localizedDescription ?? "unknown", privacy: .public)")
            // Media services can reset under us; pick back up if we still want the camera.
            guard let self else { return }
            self.sessionQueue.async {
                guard self.shouldRun, let session = self.session, !session.isRunning else { return }
                session.startRunning()
                self.reportRunning()
            }
        })
    }

    private func reportRunning() {
        runningHandler?(session?.isRunning ?? false)
    }

    // MARK: Convert queue

    private func makeImage() -> UIImage? {
        guard let pixels = frames.take(maxAge: 1.5) else { return nil }
        // The sensor is landscape; `.right` turns the back camera's frame upright for portrait.
        let image = CIImage(cvPixelBuffer: pixels).oriented(.right)
        guard let cg = context.createCGImage(image, from: image.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// The only place frames arrive. Keeps the newest pixel buffer and drops the rest.
nonisolated final class FrameSink: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let frames: LatestFrame

    init(frames: LatestFrame) {
        self.frames = frames
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        frames.put(pixels)
    }
}

/// A lock-protected box holding one pixel buffer: the latest frame.
nonisolated final class LatestFrame: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer: CVPixelBuffer?
    private var receivedAt: TimeInterval = 0

    func put(_ pixels: CVPixelBuffer) {
        let now = ProcessInfo.processInfo.systemUptime
        lock.withLock {
            buffer = pixels
            receivedAt = now
        }
    }

    /// The latest buffer if it arrived within `maxAge` seconds.
    func take(maxAge: TimeInterval) -> CVPixelBuffer? {
        let now = ProcessInfo.processInfo.systemUptime
        return lock.withLock {
            now - receivedAt <= maxAge ? buffer : nil
        }
    }

    func clear() {
        lock.withLock { buffer = nil }
    }
}
