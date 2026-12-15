import SwiftUI

/// Full-screen flow: choose document → scan → review → submit.
/// Read document data is kept in memory only and discarded when the flow closes.
struct VerificationFlowView: View {
    enum Step: Hashable {
        case scan(DocumentKind)
        case review(DocumentKind, MRZResult)
    }

    var onStarted: (IdentityVerification) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var path: [Step] = []

    var body: some View {
        NavigationStack(path: $path) {
            DocumentTypeView { kind in path.append(.scan(kind)) }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }
                .navigationDestination(for: Step.self) { step in
                    switch step {
                    case .scan(let kind):
                        DocumentScanView(kind: kind) { result in path.append(.review(kind, result)) }
                    case .review(let kind, let result):
                        DocumentReviewView(kind: kind, mrz: result,
                                           onRescan: { path.removeLast() },
                                           onStarted: onStarted)
                    }
                }
        }
        .tint(Brand.interactive)
    }
}

/// Step 1: choose the document.
struct DocumentTypeView: View {
    var onSelect: (DocumentKind) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Choose your document")
                    .font(Typo.title)
                    .foregroundStyle(Brand.textPrimary)
                Text("Use a valid document in your own name.")
                    .font(Typo.callout)
                    .foregroundStyle(Brand.textSecondary)

                VStack(spacing: 0) {
                    ForEach(DocumentKind.allCases) { kind in
                        Button {
                            onSelect(kind)
                        } label: {
                            InfoRow(systemImage: kind.systemImage, title: kind.title, subtitle: kind.subtitle) {
                                if kind.canBeScanned {
                                    Image(systemName: "chevron.right")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(Brand.textSecondary)
                                } else {
                                    StatusPill(text: "Not supported yet", kind: .neutral)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!kind.canBeScanned)
                        .opacity(kind.canBeScanned ? 1 : 0.6)
                        if kind != DocumentKind.allCases.last { Divider().overlay(Brand.separator) }
                    }
                }
                .padding(.horizontal, Spacing.m)
                .cardStyle()
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.s)
        }
        .background(Brand.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }
}
