import Foundation
import SwiftUI
import EudiWalletKit

/// The EU Digital Identity Wallet inside AUTHENTIC, built on EUDI Wallet Kit (Apache-2.0).
///
/// - Documents (PID, driving licence, …) are issued over OpenID4VCI and stored by the kit in the
///   Keychain; their keys are made in the Secure Enclave and never leave this iPhone.
/// - Sharing is over OpenID4VP. The verifier's certificate is checked against the EU trusted lists
///   (reader trust is enforced), the user sees exactly what is asked and confirms with Face ID.
/// - Configuration points at the EU reference *test* services by default. These documents are test
///   documents with no legal value. Going live needs a certified wallet provider and production
///   trust lists; see docs/EU_WALLET.md.
@Observable
@MainActor
final class EUWallet {
    enum Phase: Equatable {
        case idle, loading, ready
        case failed(String)
    }

    /// A document type the test issuer can put in the wallet.
    struct Catalogue: Identifiable, Hashable {
        let id: String
        let title: String
        let subtitle: String
        let systemImage: String
    }

    static let catalogue: [Catalogue] = [
        Catalogue(id: "eu.europa.ec.eudi.pid.1", title: "Personal ID (PID)",
                  subtitle: "Name, date of birth, nationality", systemImage: "person.text.rectangle"),
        Catalogue(id: "org.iso.18013.5.1.mDL", title: "Driving licence (mDL)",
                  subtitle: "ISO 18013-5 mobile driving licence", systemImage: "car"),
    ]

    private(set) var documents: [WalletDocument] = []
    private(set) var phase: Phase = .idle

    @ObservationIgnored private var kit: EudiWallet?

    // MARK: Configuration (Info.plist keys override the test defaults)

    static let issuerName = "eudi_issuer"

    static var issuerURL: String {
        plist("EUDIIssuerURL") ?? "https://issuer.eudiw.dev"
    }

    static var walletProviderURL: URL {
        URL(string: plist("EUDIWalletProviderURL") ?? "https://wallet-provider.eudiw.dev")!
    }

    /// OAuth client id this wallet presents to issuers. It must equal the `sub` of the wallet
    /// attestation the wallet provider signs, or the issuer answers `invalid_client`.
    /// The EU reference wallet provider (wallet-provider.eudiw.dev) always signs `eudiw-abca`.
    static var clientId: String {
        plist("EUDIClientId") ?? "eudiw-abca"
    }

    /// Where the issuer's login page returns to; `authentic` is AUTHENTIC's own URL scheme.
    static let redirectURI = URL(string: "authentic://eudi-authorization")!

    /// True while the wallet points at the EU reference test services.
    static var isTestEnvironment: Bool {
        issuerURL.hasSuffix("eudiw.dev") || walletProviderURL.host?.hasSuffix("eudiw.dev") == true
    }

    private static func plist(_ key: String) -> String? {
        let value = Bundle.main.object(forInfoDictionaryKey: key) as? String
        return (value?.isEmpty ?? true) ? nil : value
    }

    // MARK: Kit

    private func wallet() throws -> EudiWallet {
        if let kit { return kit }
        // DER trust anchors of the EUDI reference environment (from EUDI Wallet Kit's test resources).
        let euCA = Self.certificate("pidissuerca02_eu")
        let anchors = [euCA, Self.certificate("pidissuerca02_ut")].compactMap { $0 }
        guard let euCA else { throw EUWalletError.missingTrustAnchors }

        let trust = TrustConfiguration(
            trustSource: .etsi(.eudiRef(loteSignerTrustAnchors: [euCA])),
            fallbackTrustSource: .staticList(.init(rootCertificates: anchors)),
            defaultPolicy: .enforce,          // reject documents from untrusted issuers
            requireSignedMetadata: true,      // issuer metadata must be signed
            statusTrustPolicy: .warning,      // test lists: revocation-list signers may be missing
            readerTrustPolicy: .enforce       // never share with a verifier whose certificate is untrusted
        )
        let config = EudiWalletConfiguration(
            serviceName: "org.authic.eudi",
            userAuthenticationRequired: true, // Face ID / passcode before every issue and share
            uiCulture: Locale.current.language.languageCode?.identifier
        )
        let issuer = OpenId4VciConfiguration(
            credentialIssuerURL: Self.issuerURL,
            clientId: Self.clientId,
            keyAttestationsConfig: KeyAttestationConfiguration(
                walletAttestationsProvider: WalletProviderClient(baseURL: Self.walletProviderURL)
            ),
            authFlowRedirectionURI: Self.redirectURI,
            requireDpop: true,
            issuerMetadataPolicy: trust.issuerMetadataPolicy
        )
        let made = try EudiWallet(eudiWalletConfig: config, trustConfig: trust,
                                  openID4VciConfigurations: [Self.issuerName: issuer])
        kit = made
        return made
    }

    private static func certificate(_ name: String) -> Data? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "der") else { return nil }
        return try? Data(contentsOf: url)
    }

    // MARK: Documents

    func refresh() async {
        if case .idle = phase { phase = .loading }
        do {
            let wallet = try wallet()
            try await wallet.loadDocuments(status: .issued)
            documents = wallet.storage.docModels.map { model in
                WalletDocument(
                    id: model.id,
                    title: model.displayName ?? model.docType,
                    docType: model.docType,
                    issuer: model.issuerDisplay?.first?.name,
                    validUntil: model.validUntil,
                    claims: model.docClaims.map { WalletClaim(id: $0.id, label: $0.displayName ?? $0.name, value: $0.stringValue) }
                )
            }
            phase = .ready
        } catch {
            phase = .failed(Self.message(for: error))
        }
    }

    /// Asks the issuer for a new document of this type. The issuer shows its own login page.
    func issue(_ item: Catalogue) async throws {
        let response = try await wallet().issueDocuments(
            issuerName: Self.issuerName,
            configuration: [DocumentIssuanceConfiguration(docTypeIdentifier: .msoMdoc(docType: item.id))],
            promptMessage: "Confirm to add \(item.title) to your wallet"
        )
        await refresh()
        if response.documents.isEmpty, let failure = response.failures.first { throw failure.error }
    }

    func resolveOffer(_ uri: String) async throws -> OfferedIssuanceModel {
        try await wallet().resolveOfferUrlDocTypes(offerUri: uri, authFlowRedirectionURI: Self.redirectURI)
    }

    func accept(offer uri: String, model: OfferedIssuanceModel, txCode: String?) async throws {
        let response = try await wallet().issueDocumentsByOfferUrl(
            offerUri: uri, docTypes: model.docModels, txCodeValue: txCode,
            promptMessage: "Confirm to add the offered documents"
        )
        await refresh()
        if response.documents.isEmpty, let failure = response.failures.first { throw failure.error }
    }

    func delete(_ document: WalletDocument) async throws {
        try await wallet().deleteDocument(id: document.id, status: .issued)
        await refresh()
    }

    // MARK: Sharing

    /// Starts a presentation from a verifier's link and fetches its request.
    /// Check `session.uiError` and `session.readerAuthenticationStatus` before showing anything.
    func beginPresentation(_ link: String) async throws -> PresentationSession {
        let wallet = try wallet()
        try await wallet.loadDocuments(status: .issued)
        let session = await wallet.beginPresentation(flow: .openid4vp(qrCode: Data(link.utf8)))
        _ = await session.receiveRequest()
        return session
    }

    static func message(for error: Error) -> String {
        if let walletError = error as? EUWalletError { return walletError.localizedDescription }
        let text = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        return text.isEmpty ? "Something went wrong with the EU wallet." : text
    }
}

struct WalletDocument: Identifiable, Hashable {
    let id: String
    let title: String
    let docType: String
    let issuer: String?
    let validUntil: Date?
    let claims: [WalletClaim]

    var isExpired: Bool { validUntil.map { $0 < .now } ?? false }

    var systemImage: String {
        EUWallet.catalogue.first { $0.id == docType }?.systemImage ?? "doc.text"
    }
}

struct WalletClaim: Identifiable, Hashable {
    let id: String
    let label: String
    let value: String
}

enum EUWalletError: LocalizedError {
    case missingTrustAnchors
    case walletProviderRefused
    case noMatchingDocuments
    case untrustedVerifier

    var errorDescription: String? {
        switch self {
        case .missingTrustAnchors: "The EU trust certificates are missing from this build."
        case .walletProviderRefused: "The wallet provider did not confirm this wallet. Try again later."
        case .noMatchingDocuments: "You don't have the documents this verifier asks for."
        case .untrustedVerifier: "This verifier could not be verified. Nothing was shared."
        }
    }
}
