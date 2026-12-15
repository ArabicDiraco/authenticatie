import SwiftUI

/// Step 3: Review Capture, as in the design: the photo, three checks that are really computed
/// on the device, and the details that were read. Nothing here verifies anyone and nothing is
/// sent yet: "My ID is Readable" only moves on to the next step.
struct DocumentReviewView: View {
    let kind: DocumentKind
    let capture: ScanCapture
    var onRetake: () -> Void
    var onReadable: () -> Void

    private var mrz: MRZResult { capture.mrz }

    private struct Check: Identifiable {
        let id: String
        let passed: Bool
        let text: String
    }

    /// The three checks under the photo. All must pass to continue.
    private var checks: [Check] {
        let failed = mrz.checks.filter { !$0.isValid }.map(\.field)
        let expiry = mrz.expiry
        let notExpired = expiry.map { $0 >= Calendar.current.startOfDay(for: .now) } ?? false
        return [
            Check(id: "digits", passed: failed.isEmpty,
                  text: failed.isEmpty ? "All lines are sharp and read correctly"
                                       : "Some characters weren't read correctly (\(failed.joined(separator: ", ")))"),
            Check(id: "type", passed: kind.matches(documentCode: mrz.documentCode),
                  text: kind.matches(documentCode: mrz.documentCode) ? "This is a \(kind.title.lowercased())"
                                                                    : "This doesn't look like a \(kind.title.lowercased())"),
            Check(id: "expiry", passed: notExpired,
                  text: expiry == nil ? "The expiry date couldn't be read"
                        : notExpired ? "Valid until \(Self.format(expiry!))" : "Expired on \(Self.format(expiry!))"),
        ]
    }

    private var canContinue: Bool { checks.allSatisfy(\.passed) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                VStack(spacing: 0) {
                    photo
                        .padding(Spacing.s)
                    Rectangle().fill(Brand.separator).frame(height: 1)
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        ForEach(checks) { check in
                            Label {
                                Text(check.text)
                                    .foregroundStyle(Brand.textPrimary)
                            } icon: {
                                Image(systemName: check.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .foregroundStyle(check.passed ? Brand.success : Brand.danger)
                            }
                            .font(Typo.callout)
                        }
                    }
                    .padding(Spacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .cardStyle()

                GroupedSection("Details read from your document") {
                    field("Surname", mrz.surname)
                    field("Given names", mrz.givenNames.isEmpty ? "–" : mrz.givenNames)
                    field("Document number", mrz.documentNumber)
                    field("Nationality", mrz.nationality)
                    field("Date of birth", mrz.birth().map(Self.format) ?? mrz.birthDate)
                    field("Sex", sexLabel)
                    field("Expiry date", mrz.expiry.map(Self.format) ?? mrz.expiryDate)
                    field("Issued by", mrz.issuingState, last: true)
                }

                Text("Only continue if these details match your document and it's yours. They stay on this device and are discarded when you close the flow.")
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.s)
            .padding(.bottom, Spacing.l)
        }
        .background(Brand.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Spacing.s) {
                PillButton(title: "My ID is Readable", isEnabled: canContinue, action: onReadable)
                PillButton(title: "Retake Photo", style: .outline, action: onRetake)
            }
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(Brand.background)
        }
        .navigationHeader("Review Scan", subtitle: "Check if all details are clearly legible")
    }

    @ViewBuilder
    private var photo: some View {
        if let image = capture.photo {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 200)
                .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                .accessibilityLabel("Photo of your document")
        } else {
            VStack(spacing: Spacing.xs) {
                Image(systemName: kind.systemImage)
                    .font(.system(size: 34, weight: .light))
                Text("Lines entered by hand · no photo")
                    .font(Typo.footnote)
            }
            .foregroundStyle(Brand.textSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 140)
            .background(Brand.surfaceMuted, in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
        }
    }

    private var sexLabel: String {
        switch mrz.sex {
        case "M": "Male"
        case "F": "Female"
        default: "Not specified"
        }
    }

    private func field(_ label: String, _ value: String, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
                Spacer(minLength: Spacing.m)
                Text(value)
                    .font(Typo.callout.weight(.medium))
                    .foregroundStyle(Brand.textPrimary)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.vertical, Spacing.s)
            if !last { Divider().overlay(Brand.separator) }
        }
        .accessibilityElement(children: .combine)
    }

    private static func format(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .long, time: .omitted)
        style.timeZone = TimeZone(identifier: "UTC")!
        return date.formatted(style)
    }
}
