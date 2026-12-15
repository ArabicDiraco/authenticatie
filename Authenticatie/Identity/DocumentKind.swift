import Foundation

/// The documents a user can choose. Raw values match the API's `documentType`.
enum DocumentKind: String, CaseIterable, Identifiable, Hashable {
    case passport
    case uaeEmiratesId = "uae_emirates_id"
    case europeanId = "european_id"
    case drivingLicence = "driving_licence"
    case residencePermit = "residence_permit"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .passport: "Passport"
        case .uaeEmiratesId: "UAE Emirates ID"
        case .europeanId: "European ID card"
        case .drivingLicence: "Driving licence"
        case .residencePermit: "Residence permit"
        }
    }

    var subtitle: String {
        switch self {
        case .passport: "Any country"
        case .uaeEmiratesId: "Card issued in the UAE"
        case .europeanId: "National ID card from an EU/EEA country"
        case .drivingLicence: "Can't be read automatically yet"
        case .residencePermit: "Residence card with a machine-readable zone"
        }
    }

    var systemImage: String {
        switch self {
        case .passport: "book.closed"
        case .drivingLicence: "car"
        default: "person.text.rectangle"
        }
    }

    /// Only documents with a machine-readable zone (MRZ) can be read on the device.
    /// Most driving licences have none.
    var canBeScanned: Bool { self != .drivingLicence }

    /// Passports use TD3 (2 lines); ID cards TD1 (3 lines); residence permits exist in both.
    var expectedFormat: MRZResult.Format? {
        switch self {
        case .passport: .td3
        case .uaeEmiratesId, .europeanId: .td1
        case .residencePermit, .drivingLicence: nil
        }
    }

    var scanHint: String {
        switch expectedFormat {
        case .td3: "Open the photo page and scan the two lines of letters and <<< at the bottom."
        case .td1: "Turn the card over and scan the three lines of letters and <<< at the bottom."
        case nil: "Scan the lines of letters and <<< on your document."
        }
    }

    /// Whether the document code printed in the MRZ fits the chosen kind
    /// ("P…" passports; "I", "A" or "C" identity cards and permits).
    func matches(documentCode code: String) -> Bool {
        guard let first = code.first else { return false }
        switch self {
        case .passport: return first == "P"
        case .uaeEmiratesId, .europeanId, .residencePermit: return "IAC".contains(first)
        case .drivingLicence: return false
        }
    }
}
