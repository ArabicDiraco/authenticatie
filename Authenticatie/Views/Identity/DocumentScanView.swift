import SwiftUI
import UIKit
import VisionKit

/// Step 2: scan the document, as in the design (frame corners, tips, shutter and torch).
/// Live text recognition reads the machine-readable zone on the device; the shutter is enabled
/// only once every MRZ check digit is valid, then takes one photo for the review step.
/// Nothing is stored or uploaded.
struct DocumentScanView: View {
    let kind: DocumentKind
    var onCapture: (ScanCapture) -> Void

    @State private var camera = DocumentCamera()
    @State private var reading: MRZResult?
    @State private var isCapturing = false
    @State private var torchOn = false
    @State private var showingManualEntry = false

    private var scannerAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    private var subtitle: String {
        kind.expectedFormat == .td3 ? "Align the photo page inside the frame" : "Align the back of the card inside the frame"
    }

    var body: some View {
        Group {
            if scannerAvailable {
                scanner
            } else {
                unavailable
            }
        }
        .navigationHeader("Scan \(kind.title)", subtitle: subtitle)
        .sheet(isPresented: $showingManualEntry) {
            ManualMRZEntryView(kind: kind) { result in
                showingManualEntry = false
                onCapture(ScanCapture(mrz: result, photo: nil))
            }
        }
        .onDisappear { if torchOn { torchOn = Torch.set(false) } }
    }

    private var scanner: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.black
                MRZTextScanner(expecting: kind.expectedFormat, camera: camera) { result in
                    if reading != result { reading = result }
                }
                GeometryReader { proxy in
                    let width = proxy.size.width - 48
                    let height = width / 1.42
                    ScanFrameCorners(length: 30, radius: 12)
                        .stroke(reading == nil ? Color.white.opacity(0.9) : Brand.success,
                                style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .frame(width: width, height: height)
                        .position(x: proxy.size.width / 2, y: proxy.size.height * 0.42)
                        .animation(Motion.standard, value: reading == nil)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: Spacing.m) {
                    Text("Keep document flat · Ensure good lighting")
                        .font(Typo.footnote)
                        .foregroundStyle(.white)
                        .padding(.horizontal, Spacing.s)
                        .padding(.vertical, Spacing.xs)
                        .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                    Text(reading == nil
                         ? "Ensure all 4 corners are visible and the lines at the bottom are readable"
                         : "All lines read correctly. Tap the shutter.")
                        .font(Typo.callout.weight(.medium))
                        .foregroundStyle(Brand.textPrimary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, Spacing.m)
                        .padding(.vertical, Spacing.s)
                        .background(Brand.surface.opacity(0.95), in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                        .padding(.horizontal, Spacing.xl)
                        .animation(Motion.standard, value: reading == nil)
                }
                .padding(.bottom, Spacing.m)
            }

            controls
        }
        .background(Color.black.ignoresSafeArea())
    }

    private var controls: some View {
        HStack {
            Button {
                showingManualEntry = true
            } label: {
                Image(systemName: "keyboard")
                    .font(.system(size: 18))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.15), in: Circle())
            }
            .accessibilityLabel("Type the lines instead")

            Spacer()

            Button {
                Task { await capture() }
            } label: {
                ZStack {
                    Circle().strokeBorder(.white, lineWidth: 4).frame(width: 74, height: 74)
                    Circle().fill(.white).frame(width: 60, height: 60)
                    if isCapturing {
                        ProgressView().tint(Brand.textPrimary)
                    } else {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(Brand.textPrimary)
                    }
                }
                .opacity(reading == nil ? 0.4 : 1)
            }
            .disabled(reading == nil || isCapturing)
            .accessibilityLabel("Take photo")
            .accessibilityHint(reading == nil ? "Available once the lines at the bottom are read" : "")

            Spacer()

            Button {
                torchOn = Torch.set(!torchOn)
            } label: {
                Image(systemName: torchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.15), in: Circle())
            }
            .opacity(Torch.isAvailable ? 1 : 0)
            .disabled(!Torch.isAvailable)
            .accessibilityLabel(torchOn ? "Turn torch off" : "Turn torch on")
        }
        .padding(.horizontal, Spacing.xl)
        .padding(.vertical, Spacing.m)
    }

    private var unavailable: some View {
        VStack(spacing: Spacing.m) {
            Spacer()
            IconTile(systemImage: "camera.slash", size: 64)
            Text("Camera not available")
                .font(Typo.title2)
                .foregroundStyle(Brand.textPrimary)
            Text("Allow AUTHENTIC to use the camera in Settings, or type the lines at the bottom of your document.")
                .font(Typo.callout)
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
            Spacer()
            PillButton(title: "Type the lines") { showingManualEntry = true }
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.bottom, Spacing.l)
        .background(Brand.background.ignoresSafeArea())
    }

    private func capture() async {
        guard let result = reading, !isCapturing else { return }
        isCapturing = true
        defer { isCapturing = false }
        let photo = await camera.capturePhoto()
        if torchOn { torchOn = Torch.set(false) }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onCapture(ScanCapture(mrz: result, photo: photo))
    }
}

/// Gives the SwiftUI view a way to take a still photo with the running scanner.
@MainActor
final class DocumentCamera {
    weak var scanner: DataScannerViewController?

    /// One still image, or nil if the camera couldn't take it (the review step then shows none).
    func capturePhoto() async -> UIImage? {
        guard let scanner else { return nil }
        do {
            return try await scanner.capturePhoto()
        } catch {
            return nil
        }
    }
}

/// Fallback: type or paste the MRZ (also how the flow is tested in the simulator).
struct ManualMRZEntryView: View {
    let kind: DocumentKind
    var onRead: (MRZResult) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Type each line exactly as printed, including every <. Use a new line for each row.")
                    .font(Typo.callout)
                    .foregroundStyle(Brand.textSecondary)
                TextEditor(text: $text)
                    .font(.system(size: 14, design: .monospaced))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .scrollContentBackground(.hidden)
                    .padding(Spacing.s)
                    .frame(height: 140)
                    .background(Brand.surfaceMuted, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                    .onChange(of: text) { errorMessage = nil }
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.circle")
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.danger)
                }
                Spacer()
                PillButton(title: "Continue", isEnabled: !text.isEmpty) { submit() }
            }
            .padding(Spacing.m)
            .background(Brand.background.ignoresSafeArea())
            .navigationTitle("Enter the lines")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func submit() {
        guard let result = MRZParser.parse(text) else {
            errorMessage = kind.expectedFormat == .td3
                ? "A passport has 2 lines of 44 characters."
                : "An ID card has 3 lines of 30 characters."
            return
        }
        guard result.allCheckDigitsValid else {
            let fields = result.checks.filter { !$0.isValid }.map(\.field).joined(separator: ", ")
            errorMessage = "Some characters don't match their check digits (\(fields)). Check what you typed."
            return
        }
        onRead(result)
    }
}

/// Live text recognition. Reports the latest fully valid MRZ in view (nil until there is one).
private struct MRZTextScanner: UIViewControllerRepresentable {
    var expecting: MRZResult.Format?
    let camera: DocumentCamera
    var onUpdate: (MRZResult?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(expecting: expecting, onUpdate: onUpdate)
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.text()],
            qualityLevel: .accurate,
            recognizesMultipleItems: true,
            isHighFrameRateTrackingEnabled: false,
            isGuidanceEnabled: true,
            isHighlightingEnabled: false
        )
        scanner.delegate = context.coordinator
        camera.scanner = scanner
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onUpdate = onUpdate
        if !scanner.isScanning {
            try? scanner.startScanning()
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let expecting: MRZResult.Format?
        var onUpdate: (MRZResult?) -> Void
        private var lastValid: (result: MRZResult, at: Date)?

        init(expecting: MRZResult.Format?, onUpdate: @escaping (MRZResult?) -> Void) {
            self.expecting = expecting
            self.onUpdate = onUpdate
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            evaluate(allItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            evaluate(allItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didRemove removedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            evaluate(allItems)
        }

        /// Only a result whose check digits all pass is reported. A valid read is kept for 1.5 s so
        /// one blurry frame doesn't switch the shutter off; after that nil, so it turns off when the
        /// document leaves the frame.
        private func evaluate(_ items: [RecognizedItem]) {
            let transcripts = items.compactMap { item -> String? in
                if case .text(let text) = item { return text.transcript }
                return nil
            }
            if let result = MRZScanAssembler.match(transcripts, expecting: expecting) {
                lastValid = (result, .now)
                onUpdate(result)
            } else if let lastValid, Date.now.timeIntervalSince(lastValid.at) < 1.5 {
                onUpdate(lastValid.result)
            } else {
                lastValid = nil
                onUpdate(nil)
            }
        }
    }
}
