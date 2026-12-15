import AVFoundation
import SwiftUI
import UIKit

/// The camera for "Scan code": reads QR codes (two-step setup codes, and login pages that still
/// show a QR code) through AVFoundation, and the round AUTHENTIC Dot Code through `DotCode` on the
/// camera frames. Either way the result is the code's text: a Dot Code is turned into the same
/// `authentic://login/…` link its QR code would carry.
struct CodeScannerView: UIViewControllerRepresentable {
    var onFound: (String) -> Void

    /// The camera exists and the user hasn't refused it.
    static var isAvailable: Bool {
        guard AVCaptureDevice.default(for: .video) != nil else { return false }
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        return status != .denied && status != .restricted
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onFound: onFound)
    }

    func makeUIViewController(context: Context) -> CameraViewController {
        let controller = CameraViewController()
        let coordinator = context.coordinator
        controller.camera = CodeCamera { text in
            DispatchQueue.main.async { coordinator.onFound(text) }
        }
        return controller
    }

    func updateUIViewController(_ controller: CameraViewController, context: Context) {
        context.coordinator.onFound = onFound
    }

    static func dismantleUIViewController(_ controller: CameraViewController, coordinator: Coordinator) {
        controller.camera?.stop()
    }

    final class Coordinator {
        var onFound: (String) -> Void

        init(onFound: @escaping (String) -> Void) {
            self.onFound = onFound
        }
    }
}

final class CameraViewController: UIViewController {
    var camera: CodeCamera?
    private var preview: AVCaptureVideoPreviewLayer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        guard let camera else { return }
        let layer = AVCaptureVideoPreviewLayer(session: camera.session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        preview = layer
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        camera?.start()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        camera?.stop()
    }
}

/// Owns the capture session; everything here runs on its own queue, never the main thread.
final class CodeCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureMetadataOutputObjectsDelegate,
    @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "org.authic.code-scanner")
    private let onFound: @Sendable (String) -> Void
    private var configured = false
    private var frameNumber = 0
    private var small: [UInt8] = []

    init(onFound: @escaping @Sendable (String) -> Void) {
        self.onFound = onFound
    }

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            queue.async { self.run() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted { self.queue.async { self.run() } }
            }
        default:
            break
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    private func run() {
        if !configured { configure() }
        if configured && !session.isRunning { session.startRunning() }
    }

    private func configure() {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input)
        else { return }
        session.addInput(input)
        if (try? device.lockForConfiguration()) != nil {
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            if device.isAutoFocusRangeRestrictionSupported { device.autoFocusRangeRestriction = .near }
            device.unlockForConfiguration()
        }

        let metadata = AVCaptureMetadataOutput()
        if session.canAddOutput(metadata) {
            session.addOutput(metadata)
            metadata.setMetadataObjectsDelegate(self, queue: queue)
            if metadata.availableMetadataObjectTypes.contains(.qr) { metadata.metadataObjectTypes = [.qr] }
        }

        let video = AVCaptureVideoDataOutput()
        video.alwaysDiscardsLateVideoFrames = true
        // Bi-planar YUV: plane 0 is the greyscale (luma) image the Dot Code reader needs.
        video.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        if session.canAddOutput(video) {
            session.addOutput(video)
            video.setSampleBufferDelegate(self, queue: queue)
        }
        configured = true
    }

    // QR codes.
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        for case let code as AVMetadataMachineReadableCodeObject in metadataObjects {
            if let text = code.stringValue {
                onFound(text)
                return
            }
        }
    }

    // Dot Codes: every third frame, at half resolution (640×360 is plenty and four times faster).
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        frameNumber += 1
        guard frameNumber % 3 == 0, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard CVPixelBufferGetPlaneCount(buffer) >= 1, let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return }
        let width = CVPixelBufferGetWidthOfPlane(buffer, 0) / 2
        let height = CVPixelBufferGetHeightOfPlane(buffer, 0) / 2
        let bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let luma = base.assumingMemoryBound(to: UInt8.self)
        if small.count != width * height { small = [UInt8](repeating: 0, count: width * height) }
        for y in 0..<height {
            let row = luma + (2 * y) * bytesPerRow
            for x in 0..<width { small[y * width + x] = row[2 * x] }
        }
        if let login = DotCode.read(gray: small, width: width, height: height) {
            onFound(login.appLink { LoginLink.hash(id: $0, token: $1, code: $2) })
        }
    }
}
