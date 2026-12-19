import SwiftUI
import UIKit

/// What the scan step hands to the review step. The photo stays in memory only and is
/// discarded when the flow closes; it is never uploaded or written to disk.
struct ScanCapture: Hashable {
    let id = UUID()
    let mrz: MRZResult
    let photo: UIImage?

    static func == (lhs: ScanCapture, rhs: ScanCapture) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// Full-screen flow, as in the design: 1 select document → 2 scan → 3 review capture →
/// 4 selfie & face match (not available yet: says so) → 5 submitted / processing.
struct VerificationFlowView: View {
    enum Step: Hashable {
        case scan(DocumentKind)
        case review(DocumentKind, ScanCapture)
        case selfie(DocumentKind)
        case submitted(IdentityVerification)
    }

    /// Called with the case the server created (or already had) when the user leaves the flow.
    var onFinished: (IdentityVerification?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var path: [Step] = []

    var body: some View {
        NavigationStack(path: $path) {
            DocumentTypeView { kind in path.append(.scan(kind)) }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button {
                            onFinished(nil)
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .accessibilityLabel("Close")
                    }
                }
                .navigationDestination(for: Step.self) { step in
                    Group {
                    switch step {
                    case .scan(let kind):
                        DocumentScanView(kind: kind) { capture in path.append(.review(kind, capture)) }
                    case .review(let kind, let capture):
                        DocumentReviewView(kind: kind, capture: capture,
                                           onRetake: { path.removeLast() },
                                           onReadable: { path.append(.selfie(kind)) })
                    case .selfie(let kind):
                        SelfieStepView(kind: kind) { started in path.append(.submitted(started)) }
                    case .submitted(let verification):
                        VerificationSubmittedView(verification: verification) { onFinished(verification) }
                    }
                    }
                    .concealedWhenCaptured()
                }
        }
        .tint(Brand.textPrimary)
    }
}

/// Step 1: choose the document, then Continue.
struct DocumentTypeView: View {
    var onSelect: (DocumentKind) -> Void

    @State private var selected: DocumentKind?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack(spacing: Spacing.s) {
                    Image(systemName: "clock")
                        .foregroundStyle(Brand.textSecondary)
                    Text("Scanning takes about 2 minutes.\nHave your physical document ready.")
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.textPrimary)
                    Spacer(minLength: 0)
                }
                .padding(Spacing.s)
                .background(Brand.surfaceMuted, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                .padding(.bottom, Spacing.xs)

                ForEach(DocumentKind.allCases) { kind in
                    row(kind)
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.s)
        }
        .background(Brand.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Spacing.s) {
                Rectangle().fill(Brand.separator).frame(height: 1)
                Label("Your document is read on this device. Camera images are not stored or uploaded.",
                      systemImage: "lock.fill")
                    .font(Typo.caption.weight(.regular))
                    .foregroundStyle(Brand.textSecondary)
                    .padding(.horizontal, Spacing.m)
                PillButton(title: "Continue", isEnabled: selected != nil) {
                    if let selected { onSelect(selected) }
                }
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.s)
            }
            .background(Brand.background)
        }
        .navigationHeader("Verify Your Identity", subtitle: "Choose an official document to verify your account")
    }

    private func row(_ kind: DocumentKind) -> some View {
        let isSelected = selected == kind
        return Button {
            selected = kind
        } label: {
            HStack(spacing: Spacing.s) {
                IconTile(systemImage: kind.systemImage, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.title)
                        .font(Typo.callout.weight(.semibold))
                        .foregroundStyle(Brand.textPrimary)
                    Text(kind.canBeScanned ? kind.subtitle : "Not supported yet")
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.textSecondary)
                }
                Spacer(minLength: Spacing.xs)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "chevron.right")
                    .font(isSelected ? .body : .footnote.weight(.semibold))
                    .foregroundStyle(isSelected ? Brand.success : Brand.textSecondary.opacity(0.7))
            }
            .padding(Spacing.s)
            .background(Brand.surface, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .strokeBorder(isSelected ? Brand.primary : Brand.separator, lineWidth: isSelected ? 1.5 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!kind.canBeScanned)
        .opacity(kind.canBeScanned ? 1 : 0.5)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
