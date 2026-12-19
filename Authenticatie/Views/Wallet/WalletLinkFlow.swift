import SwiftUI
import EudiWalletKit

/// Sheet for a wallet link: an issuer's credential offer, or a verifier's request to see data.
struct WalletLinkFlow: View {
    let link: WalletLink
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            Group {
                switch link {
                case .credentialOffer(let uri): CredentialOfferView(uri: uri, onClose: onClose)
                case .presentation(let uri): PresentationRequestView(uri: uri, onClose: onClose)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { onClose() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
            }
        }
    }
}

// MARK: - Credential offer (OpenID4VCI)

private struct CredentialOfferView: View {
    let uri: String
    let onClose: () -> Void

    @Environment(EUWallet.self) private var wallet
    @State private var offer: OfferedIssuanceModel?
    @State private var txCode = ""
    @State private var errorMessage: String?
    @State private var working = false
    @State private var done = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if let errorMessage {
                    ResultBlock(systemImage: "exclamationmark.triangle.fill", tone: .warning,
                                title: "Couldn't add the document", text: errorMessage)
                } else if done {
                    ResultBlock(systemImage: "checkmark.circle.fill", tone: .success,
                                title: "Added to your wallet", text: "You can find it under EU Wallet.")
                } else if let offer {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(offer.issuerName)
                            .font(Typo.headline)
                            .foregroundStyle(Brand.highlightText)
                        Text("wants to add these documents to your wallet")
                            .font(Typo.footnote)
                            .foregroundStyle(Brand.textSecondary)
                    }
                    .padding(Spacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .highlightCardStyle()

                    GroupedSection("Documents") {
                        ForEach(Array(offer.docModels.enumerated()), id: \.offset) { index, doc in
                            if index > 0 { RowDivider() }
                            InfoRow(systemImage: "doc.text", title: doc.displayName, subtitle: doc.docTypeOrVct)
                        }
                    }

                    if offer.isTxCodeRequired {
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            Text("Code from the issuer")
                                .font(Typo.footnote)
                                .foregroundStyle(Brand.textSecondary)
                            TextField("Code", text: $txCode)
                                .keyboardType(.numberPad)
                                .textContentType(.oneTimeCode)
                                .font(Typo.headline.monospacedDigit())
                                .padding(Spacing.m)
                                .background(Brand.card, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                        }
                    }
                } else {
                    ProgressView("Checking the offer…")
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.xxl)
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.s)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Spacing.s) {
                if errorMessage != nil || done {
                    PillButton(title: "Done") { onClose() }
                } else if offer != nil {
                    PillButton(title: "Add to wallet", systemImage: "faceid",
                               isEnabled: !(offer?.isTxCodeRequired ?? false) || !txCode.isEmpty,
                               isLoading: working) { Task { await accept() } }
                    PillButton(title: "Not now", style: .outline) { onClose() }
                }
            }
            .padding(Spacing.m)
            .background(Brand.groupedBackground)
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .navigationHeader("Add document", subtitle: "EU Digital Identity Wallet")
        .task {
            do { offer = try await wallet.resolveOffer(uri) } catch { errorMessage = EUWallet.message(for: error) }
        }
    }

    private func accept() async {
        guard let offer else { return }
        working = true
        defer { working = false }
        do {
            try await wallet.accept(offer: uri, model: offer, txCode: offer.isTxCodeRequired ? txCode : nil)
            done = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            errorMessage = EUWallet.message(for: error)
        }
    }
}

// MARK: - Presentation request (OpenID4VP)

/// One requested detail. Holds the kit's element so the user's choice is applied before sending.
private struct RequestedItem: Identifiable {
    let id: String
    let label: String
    let value: String?
    let isOptional: Bool
    let isAvailable: Bool
    let setSelected: (Bool) -> Void
}

private struct RequestedDocument: Identifiable {
    let id: String
    let title: String
    let isAvailable: Bool
    let items: [RequestedItem]
}

private struct PresentationRequestView: View {
    let uri: String
    let onClose: () -> Void

    @Environment(EUWallet.self) private var wallet
    @Environment(\.openURL) private var openURL
    @State private var session: PresentationSession?
    @State private var chosenSet: [DocElements] = []
    @State private var documents: [RequestedDocument] = []
    @State private var excluded: Set<String> = []
    @State private var verifierName = "Unknown verifier"
    @State private var trust: ReaderAuthenticationStatus = .notEvaluated
    @State private var errorMessage: String?
    @State private var sending = false
    @State private var sent = false

    private var canShare: Bool {
        guard session != nil, !documents.isEmpty, documents.allSatisfy(\.isAvailable) else { return false }
        return trust == .authenticated || trust == .notApplicable
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if let errorMessage {
                    ResultBlock(systemImage: "exclamationmark.triangle.fill", tone: .warning,
                                title: "Nothing was shared", text: errorMessage)
                } else if sent {
                    ResultBlock(systemImage: "checkmark.circle.fill", tone: .success,
                                title: "Shared with \(verifierName)", text: "Only the details you approved were sent.")
                } else if session == nil {
                    ProgressView("Checking the request…")
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.xxl)
                } else {
                    verifierCard
                    ForEach(documents) { document in
                        GroupedSection(document.title, footer: document.isAvailable ? nil : "You don't have this document in your wallet.") {
                            ForEach(Array(document.items.enumerated()), id: \.element.id) { index, item in
                                if index > 0 { RowDivider() }
                                itemRow(item)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.s)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Spacing.s) {
                if errorMessage != nil || sent {
                    PillButton(title: "Done") { onClose() }
                } else if session != nil {
                    PillButton(title: "Share with Face ID", systemImage: "faceid", isEnabled: canShare,
                               isLoading: sending) { Task { await share() } }
                    PillButton(title: "Don't share", style: .outline) { Task { await decline() } }
                }
            }
            .padding(Spacing.m)
            .background(Brand.groupedBackground)
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .navigationHeader("Share data", subtitle: "EU Digital Identity Wallet")
        .concealedWhenCaptured(ownScreen: true)
        .interactiveDismissDisabled(sending)
        .task { await load() }
    }

    private var verifierCard: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(verifierName)
                .font(Typo.headline)
                .foregroundStyle(Brand.highlightText)
            switch trust {
            case .authenticated:
                StatusPill(text: "Verified by the EU trusted list", kind: .secure)
            case .notApplicable:
                StatusPill(text: "Identity of this verifier is not confirmed", kind: .warning)
            default:
                StatusPill(text: "Verifier could not be verified", kind: .warning)
            }
            Text("asks to see the details below. Only share if you started this yourself.")
                .font(Typo.footnote)
                .foregroundStyle(Brand.textSecondary)
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .highlightCardStyle()
    }

    private func itemRow(_ item: RequestedItem) -> some View {
        HStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.label)
                    .font(Typo.callout)
                    .foregroundStyle(item.isAvailable ? Brand.textPrimary : Brand.textSecondary)
                if let value = item.value, item.isAvailable {
                    Text(value)
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.textSecondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: Spacing.xs)
            if item.isOptional && item.isAvailable {
                Toggle("Share \(item.label)", isOn: Binding(
                    get: { !excluded.contains(item.id) },
                    set: { on in if on { excluded.remove(item.id) } else { excluded.insert(item.id) } }
                ))
                .labelsHidden()
                .tint(Brand.interactive)
            } else if item.isAvailable {
                Text("Required")
                    .font(Typo.caption)
                    .foregroundStyle(Brand.textSecondary)
            } else {
                Image(systemName: "minus.circle")
                    .foregroundStyle(Brand.textSecondary)
            }
        }
        .padding(.vertical, Spacing.s)
    }

    private func load() async {
        do {
            let session = try await wallet.beginPresentation(uri)
            if let error = session.uiError {
                errorMessage = error.localizedDescription
                return
            }
            trust = session.readerAuthenticationStatus
            verifierName = session.readerLegalName ?? session.readerCertIssuer ?? "Unknown verifier"
            guard trust == .authenticated || trust == .notApplicable else {
                errorMessage = session.readerCertValidationMessage ?? EUWalletError.untrustedVerifier.localizedDescription
                return
            }
            // Several sets are alternatives; use the first one this wallet can fully answer.
            let sets = session.disclosedDocumentSets.map(\.docElements).filter { !$0.isEmpty }
            guard let set = sets.first(where: { $0.allSatisfy(\.isValid) }) ?? sets.first else {
                errorMessage = EUWalletError.noMatchingDocuments.localizedDescription
                return
            }
            chosenSet = set
            documents = set.map(Self.describe)
            self.session = session
        } catch {
            errorMessage = EUWallet.message(for: error)
        }
    }

    private func share() async {
        guard let session, canShare else { return }
        sending = true
        defer { sending = false }
        for document in documents {
            for item in document.items where item.isOptional {
                item.setSelected(!excluded.contains(item.id))
            }
        }
        do {
            // The kit asks for Face ID / passcode first (userAuthenticationRequired).
            try await session.sendResponse(userAccepted: true, itemsToSend: chosenSet.items, onSuccess: { redirect in
                // A verifier may send the user back to its website; only follow https.
                guard let redirect, redirect.scheme == "https" else { return }
                Task { @MainActor in openURL(redirect) }
            })
            if let error = session.uiError {
                errorMessage = error.localizedDescription
            } else {
                sent = true
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        } catch {
            errorMessage = EUWallet.message(for: error)
        }
    }

    private func decline() async {
        if let session {
            try? await session.sendResponse(userAccepted: false, itemsToSend: [:])
        }
        onClose()
    }

    private static func describe(_ elements: DocElements) -> RequestedDocument {
        switch elements {
        case .msoMdoc(let mdoc):
            let items = mdoc.nameSpacedElements.flatMap { ns in
                ns.elements.map { element in
                    RequestedItem(id: mdoc.docId + "/" + ns.nameSpace + "/" + element.elementIdentifier,
                                  label: element.docClaim?.displayName ?? element.elementIdentifier,
                                  value: element.stringValue,
                                  isOptional: element.isOptional,
                                  isAvailable: element.isValid,
                                  setSelected: { element.isSelected = $0 })
                }
            }
            return RequestedDocument(id: mdoc.docId, title: mdoc.displayName ?? mdoc.docType,
                                     isAvailable: mdoc.isValid, items: items)
        case .sdJwt(let sdJwt):
            let items = sdJwt.sdJwtElements.map { element in
                RequestedItem(id: sdJwt.docId + "/" + element.elementPath.joined(separator: "."),
                              label: element.docClaim?.displayName ?? element.elementPath.last ?? "Detail",
                              value: element.stringValue,
                              isOptional: element.isOptional,
                              isAvailable: element.isValid,
                              setSelected: { element.isSelected = $0 })
            }
            return RequestedDocument(id: sdJwt.docId, title: sdJwt.displayName ?? sdJwt.vct,
                                     isAvailable: sdJwt.isValid, items: items)
        }
    }
}

// MARK: - Shared

private struct ResultBlock: View {
    let systemImage: String
    let tone: IconTile.Tone
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: Spacing.m) {
            IconTile(systemImage: systemImage, tone: tone, size: 64)
            Text(title)
                .font(Typo.title2)
                .foregroundStyle(Brand.textPrimary)
                .multilineTextAlignment(.center)
            Text(text)
                .font(Typo.callout)
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xxl)
    }
}
