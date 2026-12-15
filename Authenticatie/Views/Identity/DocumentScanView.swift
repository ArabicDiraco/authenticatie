import SwiftUI
import UIKit
import VisionKit

/// Step 2: read the machine-readable zone with the camera (on device, live text recognition).
/// Moves on only when all MRZ check digits are valid. No image is kept.
struct DocumentScanView: View {
    let kind: DocumentKind
    var onRead: (MRZResult) -> Void

    @State private var hasRead = false
    @State private var showingManualEntry = false

    private var scannerAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    var body: some View {
        VStack(spacing: 0) {
            if scannerAvailable {
                MRZTextScanner(expecting: kind.expectedFormat) { result in deliver(result) }
                    .ignoresSafeArea(edges: .bottom)
                    .overlay {
                        // Frame guide for the bottom of the document.
                        RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                            .strokeBorder(.white.opacity(0.9), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                            .frame(height: kind.expectedFormat == .td3 ? 90 : 120)
                            .padding(.horizontal, Spacing.l)
                            .accessibilityHidden(true)
                    }
                    .overlay(alignment: .bottom) { hintPanel }
            } else {
                unavailable
            }
        }
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingManualEntry) {
            ManualMRZEntryView(kind: kind) { result in
                showingManualEntry = false
                deliver(result)
            }
        }
        .onAppear { hasRead = false }
    }

    private var hintPanel: some View {
        VStack(spacing: Spacing.s) {
            Text(kind.scanHint)
                .font(Typo.callout.weight(.medium))
                .foregroundStyle(Brand.textPrimary)
                .multilineTextAlignment(.center)
            Text("Hold steady in good light, without glare.")
                .font(Typo.footnote)
                .foregroundStyle(Brand.textSecondary)
            Button("Type the lines instead") { showingManualEntry = true }
                .font(Typo.footnote.weight(.semibold))
                .foregroundStyle(Brand.interactive)
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity)
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .padding(Spacing.m)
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

    private func deliver(_ result: MRZResult) {
        guard !hasRead else { return }
        hasRead = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onRead(result)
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

/// Live text recognition that reports the first fully valid MRZ in view.
private struct MRZTextScanner: UIViewControllerRepresentable {
    var expecting: MRZResult.Format?
    var onFound: (MRZResult) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(expecting: expecting, onFound: onFound)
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
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onFound = onFound
        if !scanner.isScanning {
            try? scanner.startScanning()
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let expecting: MRZResult.Format?
        var onFound: (MRZResult) -> Void
        private var found = false

        init(expecting: MRZResult.Format?, onFound: @escaping (MRZResult) -> Void) {
            self.expecting = expecting
            self.onFound = onFound
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            evaluate(allItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            evaluate(allItems)
        }

        private func evaluate(_ items: [RecognizedItem]) {
            guard !found else { return }
            let transcripts = items.compactMap { item -> String? in
                if case .text(let text) = item { return text.transcript }
                return nil
            }
            guard let result = MRZScanAssembler.match(transcripts, expecting: expecting) else { return }
            found = true
            onFound(result)
        }
    }
}
