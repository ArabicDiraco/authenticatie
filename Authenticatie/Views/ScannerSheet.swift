import SwiftUI
import UIKit
import VisionKit

/// Add Account (Scan QR), as in the design: dark camera area with corner brackets and a scan
/// line, a white panel underneath with manual entry and the torch.
struct ScannerSheet: View {
    var onScan: (Account) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(ApprovalRouter.self) private var router
    @State private var errorMessage: String?
    @State private var showingManualEntry = false
    @State private var hasScanned = false
    @State private var torchOn = false
    @State private var sweep = false

    private var scannerAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                cameraArea
                bottomPanel
            }
            .background(Brand.background.ignoresSafeArea())
            .navigationHeader("Scan QR Code", subtitle: "Two-step setup code or AUTHENTIC login code")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Close")
                }
            }
            .sheet(isPresented: $showingManualEntry) {
                AddAccountView { account in
                    onScan(account)
                    dismiss()
                }
            }
            .onDisappear { if torchOn { Torch.set(false) } }
        }
    }

    private var cameraArea: some View {
        ZStack {
            Color(hex: 0x2B2F33)
            if scannerAvailable {
                QRScannerView(onFound: handle)
                frame
            } else {
                VStack(spacing: Spacing.s) {
                    Image(systemName: "camera.slash")
                        .font(.system(size: 36, weight: .light))
                    Text("Camera not available")
                        .font(Typo.headline)
                    Text("Allow AUTHENTIC to use the camera in Settings, or enter the setup key manually.")
                        .font(Typo.footnote)
                        .multilineTextAlignment(.center)
                        .opacity(0.8)
                }
                .foregroundStyle(.white)
                .padding(Spacing.xl)
            }
        }
        .overlay(alignment: .bottom) {
            HStack(alignment: .top, spacing: Spacing.s) {
                Image(systemName: errorMessage == nil ? "info.circle" : "exclamationmark.triangle")
                Text(errorMessage ?? "Scanning will automatically configure your 2FA account")
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .font(Typo.footnote)
            .foregroundStyle(.white)
            .padding(Spacing.s)
            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.small, style: .continuous).strokeBorder(.white.opacity(0.2)))
            .padding(Spacing.m)
        }
        .clipped()
    }

    private var frame: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width - 96, proxy.size.height - 140)
            ZStack {
                ScanFrameCorners(length: 34, radius: 14)
                    .stroke(Brand.success, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: side, height: side)
                Rectangle()
                    .fill(LinearGradient(colors: [Brand.success.opacity(0), Brand.success, Brand.success.opacity(0)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: side + 20, height: 2)
                    .shadow(color: Brand.success, radius: 6)
                    .offset(y: sweep ? side / 2 - 8 : -side / 2 + 8)
                    .animation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true), value: sweep)
            }
            .position(x: proxy.size.width / 2, y: (proxy.size.height - 60) / 2)
            .onAppear { sweep = true }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var bottomPanel: some View {
        VStack(spacing: Spacing.m) {
            Text("Hold your camera up to the QR code provided by the service (GitHub, Google, etc.)")
                .font(Typo.footnote)
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
            HStack(spacing: Spacing.s) {
                PillButton(title: "Enter Setup Key Manually", style: .outline) { showingManualEntry = true }
                if Torch.isAvailable {
                    Button {
                        torchOn = Torch.set(!torchOn)
                    } label: {
                        Image(systemName: torchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(Brand.textPrimary)
                            .frame(width: Size.buttonHeight, height: Size.buttonHeight)
                            .background(Brand.surface, in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Radius.button, style: .continuous).strokeBorder(Brand.separator))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(torchOn ? "Turn torch off" : "Turn torch on")
                }
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.top, Spacing.l)
        .padding(.bottom, Spacing.m)
    }

    private func handle(_ payload: String) {
        guard !hasScanned else { return }
        // "Log in with AUTHENTIC" QR from a website: hand it to the approval screen.
        if let link = LoginLink(string: payload) {
            hasScanned = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
            Task { @MainActor in
                // Let this sheet finish closing before the approval sheet opens.
                try? await Task.sleep(for: .milliseconds(650))
                router.pending = link
            }
            return
        }
        // EU wallet: an issuer's credential offer or a verifier's request to see data.
        if let link = WalletLink(string: payload) {
            hasScanned = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(650))
                router.pendingWallet = link
            }
            return
        }
        guard let account = Account(otpauth: payload) else {
            errorMessage = "This isn't a two-step verification, AUTHENTIC login or EU wallet QR code"
            return
        }
        hasScanned = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onScan(account)
        dismiss()
    }
}

private struct QRScannerView: UIViewControllerRepresentable {
    var onFound: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onFound: onFound)
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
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
        var onFound: (String) -> Void

        init(onFound: @escaping (String) -> Void) {
            self.onFound = onFound
        }

        func dataScanner(_ dataScanner: DataScannerViewController,
                         didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let barcode) = item, let payload = barcode.payloadStringValue {
                    onFound(payload)
                    return
                }
            }
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            if case .barcode(let barcode) = item, let payload = barcode.payloadStringValue {
                onFound(payload)
            }
        }
    }
}
