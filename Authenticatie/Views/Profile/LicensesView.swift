import SwiftUI

/// Open-source licences of the packages inside the app (`Resources/Licenses.json`, written by
/// `tools/collect_licenses.py`). Apache-2.0 and MIT require shipping these texts.
struct LicensesView: View {
    private let licenses = OpenSourceLicenses.bundled

    var body: some View {
        ScrollView {
            GroupedSection(footer: "The EU Wallet and its building blocks are open source. This product includes software developed by the \"Marcin Krzyzanowski\" (http://krzyzanowskim.com/). This app also uses outlines of the Inter typeface (SIL Open Font License 1.1).") {
                ForEach(licenses.packages) { package in
                    if package.id != licenses.packages.first?.id { RowDivider(inset: 0) }
                    NavigationLink {
                        LicenseTextView(package: package, texts: licenses.texts(for: package))
                    } label: {
                        HStack {
                            Text(package.name)
                                .font(Typo.callout)
                                .foregroundStyle(Brand.textPrimary)
                            Spacer()
                            Text(package.version)
                                .font(Typo.footnote)
                                .foregroundStyle(Brand.textSecondary)
                        }
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.m)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .navigationHeader("Open-Source Licences")
    }
}

private struct LicenseTextView: View {
    let package: OpenSourceLicenses.Package
    let texts: [String]

    var body: some View {
        ScrollView {
            // Lazy, by paragraph: one Text with a whole licence is slow to lay out.
            LazyVStack(alignment: .leading, spacing: Spacing.s) {
                Text(package.url)
                    .foregroundStyle(Brand.textSecondary)
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    Text(verbatim: paragraph)
                        .foregroundStyle(Brand.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .font(Typo.footnote)
            .textSelection(.enabled)
            .padding(Spacing.m)
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .navigationHeader(package.name)
    }

    private var paragraphs: [String] {
        texts.flatMap { $0.components(separatedBy: "\n\n") }.filter { !$0.isEmpty }
    }
}

struct OpenSourceLicenses: Decodable {
    struct Package: Decodable, Identifiable, Hashable {
        let name: String
        let version: String
        let url: String
        /// Indexes into `texts`; many packages share one licence text.
        let license: Int
        let notice: Int?
        var id: String { name }
    }

    let packages: [Package]
    let texts: [String]

    func texts(for package: Package) -> [String] {
        [package.license, package.notice].compactMap { $0 }.filter(texts.indices.contains).map { texts[$0] }
    }

    static let bundled: OpenSourceLicenses = {
        guard let url = Bundle.main.url(forResource: "Licenses", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let licenses = try? JSONDecoder().decode(OpenSourceLicenses.self, from: data)
        else { return OpenSourceLicenses(packages: [], texts: []) }
        return licenses
    }()
}
