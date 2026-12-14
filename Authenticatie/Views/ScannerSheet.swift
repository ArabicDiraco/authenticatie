import SwiftUI
import UIKit
import VisionKit

struct ScannerSheet: View {
    var onScan: (Account) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var errorMessage: String?
    @State private var showingManualEntry = false
    @State private var hasScanned = false

    private var scannerAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    var body: some View {
        NavigationStack {
            Group {
                if scannerAvailable {
                    QRScannerView(onFound: handle)
                        .ignoresSafeArea(edges: .bottom)
                        .overlay(alignment: .bottom) {
                            Text(errorMessage ?? "Richt de camera op de QR-code")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(errorMessage == nil ? Color.primary : Color.red)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(.thinMaterial, in: Capsule())
                                .padding(.bottom, 40)
                        }
                } else {
                    ContentUnavailableView {
                        Label("Camera niet beschikbaar", systemImage: "camera.slash")
                    } description: {
                        Text("Geef Authenticatié toegang tot de camera in Instellingen, of voer de sleutel handmatig in.")
                    } actions: {
                        Button("Handmatig invoeren") { showingManualEntry = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("QR-code scannen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleer") { dismiss() }
                }
            }
            .sheet(isPresented: $showingManualEntry) {
                AddAccountView { account in
                    onScan(account)
                    dismiss()
                }
            }
        }
    }

    private func handle(_ payload: String) {
        guard !hasScanned else { return }
        guard let account = Account(otpauth: payload) else {
            errorMessage = "Dit is geen geldige QR-code voor tweestapsverificatie"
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
            isHighlightingEnabled: true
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
