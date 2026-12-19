import SwiftUI

/// EU Digital Identity Wallet: the documents on this iPhone, and adding new ones from an issuer.
/// Sharing starts from a verifier's QR code (Scan Code on Home) or link; see `WalletLinkFlow`.
struct WalletView: View {
    @Environment(EUWallet.self) private var wallet
    @Environment(AccountStore.self) private var store
    @State private var adding: EUWallet.Catalogue?
    @State private var errorMessage: String?
    @State private var showingScanner = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if EUWallet.isTestEnvironment {
                    Label("Test environment: documents come from the EU reference issuer and have no legal value.",
                          systemImage: "testtube.2")
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.highlightText)
                        .padding(Spacing.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .highlightCardStyle()
                }

                documentsSection
                addSection

                GroupedSection("How sharing works", footer: "AUTHENTIC checks the verifier against the EU trusted lists, shows you exactly what is asked, and sends nothing until you confirm with Face ID. Your documents and their keys stay on this iPhone.") {
                    InfoRow(systemImage: "qrcode.viewfinder", title: "Scan the verifier's QR code",
                            subtitle: "Or open the link they give you")
                    RowDivider()
                    InfoRow(systemImage: "checklist", title: "Choose what to share",
                            subtitle: "Optional details can be left out")
                    RowDivider()
                    InfoRow(systemImage: "faceid", tone: .success, title: "Confirm with Face ID")
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.s)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .navigationHeader("EU Wallet", subtitle: "European Digital Identity")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingScanner = true } label: { Image(systemName: "qrcode.viewfinder") }
                    .accessibilityLabel("Scan a verifier or issuer QR code")
            }
        }
        .task { await wallet.refresh() }
        .refreshable { await wallet.refresh() }
        .sheet(isPresented: $showingScanner) {
            // Verifier and issuer QR codes open the wallet flow; a 2FA setup code still adds an account.
            ScannerSheet { account in store.add(account) }
        }
        .alert("Couldn't add the document", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private var documentsSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: "Your documents")
            switch wallet.phase {
            case .failed(let message) where wallet.documents.isEmpty:
                Text(message)
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
                    .padding(Spacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardStyle()
            case .loading where wallet.documents.isEmpty:
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(Spacing.l)
                    .cardStyle()
            default:
                if wallet.documents.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No documents yet")
                            .font(Typo.callout.weight(.semibold))
                            .foregroundStyle(Brand.textPrimary)
                        Text("Add your personal ID or driving licence below, or scan an issuer's QR code.")
                            .font(Typo.footnote)
                            .foregroundStyle(Brand.textSecondary)
                    }
                    .padding(Spacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardStyle()
                } else {
                    ForEach(wallet.documents) { document in
                        NavigationLink {
                            WalletDocumentView(document: document)
                                .concealedWhenCaptured()
                        } label: {
                            WalletDocumentCard(document: document)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var addSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: "Add a document")
            VStack(spacing: 0) {
                ForEach(Array(EUWallet.catalogue.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { RowDivider() }
                    Button {
                        Task { await add(item) }
                    } label: {
                        HStack(spacing: Spacing.s) {
                            IconTile(systemImage: item.systemImage)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(Typo.callout)
                                    .foregroundStyle(Brand.textPrimary)
                                Text(item.subtitle)
                                    .font(Typo.footnote)
                                    .foregroundStyle(Brand.textSecondary)
                            }
                            Spacer(minLength: Spacing.xs)
                            if adding == item {
                                ProgressView()
                            } else {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 22))
                                    .foregroundStyle(Brand.interactive)
                            }
                        }
                        .padding(.vertical, Spacing.s)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(adding != nil)
                }
            }
            .padding(.horizontal, Spacing.m)
            .cardStyle()
        }
    }

    private func add(_ item: EUWallet.Catalogue) async {
        adding = item
        defer { adding = nil }
        do {
            try await wallet.issue(item)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            errorMessage = EUWallet.message(for: error)
        }
    }
}

/// Diro-style document card: pale blue, icon, title, issuer and validity.
struct WalletDocumentCard: View {
    let document: WalletDocument

    var body: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: document.systemImage)
                .font(.system(size: 20))
                .foregroundStyle(Brand.highlightText)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.7), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(document.title)
                    .font(Typo.callout.weight(.semibold))
                    .foregroundStyle(Brand.highlightText)
                Text(subtitle)
                    .font(Typo.footnote)
                    .foregroundStyle(document.isExpired ? Brand.danger : Brand.textSecondary)
            }
            Spacer(minLength: Spacing.xs)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Brand.textSecondary.opacity(0.7))
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .highlightCardStyle()
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        var parts: [String] = []
        if let issuer = document.issuer { parts.append(issuer) }
        if let until = document.validUntil {
            parts.append((document.isExpired ? "Expired " : "Valid until ") + until.formatted(date: .abbreviated, time: .omitted))
        }
        return parts.isEmpty ? "Stored on this iPhone" : parts.joined(separator: " · ")
    }
}

/// All details of one document, hidden until the user asks to see them.
struct WalletDocumentView: View {
    let document: WalletDocument
    @Environment(EUWallet.self) private var wallet
    @Environment(\.dismiss) private var dismiss
    @State private var revealed = false
    @State private var confirmingDelete = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                WalletDocumentCard(document: document)

                GroupedSection("Details", footer: "Read from the signed document on this iPhone. Verifiers only receive what you approve.") {
                    ForEach(Array(document.claims.enumerated()), id: \.element.id) { index, claim in
                        if index > 0 { RowDivider() }
                        HStack(alignment: .firstTextBaseline) {
                            Text(claim.label)
                                .font(Typo.footnote)
                                .foregroundStyle(Brand.textSecondary)
                            Spacer(minLength: Spacing.s)
                            Text(revealed ? claim.value : "••••••")
                                .font(Typo.callout)
                                .foregroundStyle(Brand.textPrimary)
                                .multilineTextAlignment(.trailing)
                                .textSelection(.disabled)
                        }
                        .padding(.vertical, Spacing.s)
                    }
                }
                .concealedWhenCaptured()

                PillButton(title: revealed ? "Hide details" : "Show details", style: .secondary,
                           systemImage: revealed ? "eye.slash" : "eye") { revealed.toggle() }
                PillButton(title: "Remove from wallet", style: .outline, systemImage: "trash") { confirmingDelete = true }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.s)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .navigationHeader(document.title, subtitle: document.issuer)
        .confirmationDialog("Remove \(document.title)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                Task {
                    do {
                        try await wallet.delete(document)
                        dismiss()
                    } catch {
                        errorMessage = EUWallet.message(for: error)
                    }
                }
            }
        } message: {
            Text("The document and its keys are deleted from this iPhone. You can ask the issuer for it again.")
        }
        .alert("Couldn't remove the document", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }
}
