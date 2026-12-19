import SwiftUI
import WebKit

/// Secure Browser: a private, sandboxed browser that opens government sign-in sites only
/// (DigiD, MijnOverheid, Belastingdienst, …). Rules: `GovBrowserPolicy`, session: `SecureBrowserModel`.
struct SecureBrowserView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model = SecureBrowserModel()
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    @State private var country = GovBrowserPolicy.defaultCountry

    var body: some View {
        VStack(spacing: 0) {
            if model.isOnStartPage {
                startPage
            } else {
                addressBar
                if model.isLoading {
                    ProgressView(value: model.progress)
                        .tint(Brand.interactive)
                }
            }
            if let webView = model.webView {
                WebViewContainer(webView: webView)
                    // The start page sits on top; the web view stays alive underneath so Back works.
                    .frame(maxHeight: model.isOnStartPage ? 0 : .infinity)
                    .opacity(model.isOnStartPage ? 0 : 1)
            }
            toolbar
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .overlay(alignment: .top) { noticeBanner }
        .concealedWhenCaptured(ownScreen: true)
        .task { await model.prepare() }
        .onDisappear { model.close() }
        .animation(Motion.screen, value: model.isOnStartPage)
        .animation(Motion.screen, value: model.notice)
        .confirmationDialog("Open the sign-in app?", isPresented: appLinkBinding, titleVisibility: .visible) {
            Button("Open app") { model.openPendingAppLink() }
            Button("Cancel", role: .cancel) { model.pendingAppLink = nil }
        } message: {
            Text("\(model.currentURL?.host ?? "This government site") wants to open another app to finish signing in. Only continue if you started this sign-in.")
        }
    }

    // MARK: - Start page

    /// Same layout as Home: wordmark header, large title, then plain sections on white.
    private var startPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                header
                VStack(alignment: .leading, spacing: Spacing.l) {
                    searchField
                    if model.setupFailed {
                        Text("The Secure Browser couldn't start its protection, so it won't open any site.")
                            .font(Typo.footnote)
                            .foregroundStyle(Brand.danger)
                    }
                    siteGrid
                    protections
                }
                .padding(.horizontal, Spacing.m)
            }
            .padding(.bottom, Spacing.xxl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Brand.groupedBackground)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(spacing: Spacing.s) {
                Wordmark(height: 19)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Brand.textPrimary)
                        .frame(width: 40, height: 40)
                        .background(Brand.surface, in: Circle())
                        .overlay(Circle().strokeBorder(Brand.separator, lineWidth: 1))
                }
                .accessibilityLabel("Close Secure Browser")
            }
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("Secure Browser")
                    .font(Typo.largeTitle)
                    .foregroundStyle(Brand.textPrimary)
                Text("Government sign-in only. Nothing is saved.")
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.top, Spacing.xs)
    }

    private var searchField: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Brand.textSecondary)
            TextField("", text: $query,
                      prompt: Text("Search or enter address").foregroundStyle(Brand.textSecondary))
                .font(Typo.body)
                .foregroundStyle(Brand.textPrimary)
                .focused($searchFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.webSearch)
                .submitLabel(.go)
                .onSubmit(submit)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Brand.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, Spacing.m)
        .frame(height: 52)
        .background(Brand.card, in: Capsule())
    }

    private var siteGrid: some View {
        let searching = !query.trimmingCharacters(in: .whitespaces).isEmpty
        let sites = searching ? GovBrowserPolicy.matchingSites(query) : GovBrowserPolicy.sites(in: country)
        return VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: searching ? "Results" : "Government sign-in")
            if !searching { countryPicker }
            if sites.isEmpty {
                Text("No government site matches “\(query)”. Only official government sign-in sites can be opened here.")
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(sites.enumerated()), id: \.element.id) { index, site in
                        if index > 0 { RowDivider(inset: 56) }
                        siteRow(site, showCountry: searching)
                    }
                }
                .padding(.horizontal, Spacing.m)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            }
        }
    }

    private var countryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.xs) {
                ForEach(GovBrowserPolicy.countries) { c in
                    let selected = c.code == country
                    Button { country = c.code } label: {
                        HStack(spacing: 6) {
                            FlagImage(asset: c.flagAsset)
                            Text(c.name).font(Typo.footnote.weight(selected ? .semibold : .regular))
                        }
                        .padding(.horizontal, Spacing.s)
                        .frame(height: 34)
                        .foregroundStyle(selected ? Brand.onPrimary : Brand.textPrimary)
                        .background(selected ? Brand.primary : Brand.card, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        .scrollClipDisabled()
    }

    private func siteRow(_ site: GovBrowserPolicy.Site, showCountry: Bool) -> some View {
        Button {
            searchFocused = false
            model.open(site.start)
        } label: {
            HStack(spacing: Spacing.s) {
                ServiceIcon(name: site.name, domain: site.domain, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(site.name)
                        .font(Typo.callout.weight(.semibold))
                        .foregroundStyle(Brand.textPrimary)
                    HStack(spacing: 4) {
                        Image(systemName: "lock.fill").font(.system(size: 9, weight: .semibold))
                        Text(site.shortURL)
                    }
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.successText)
                    Text(showCountry ? "\(GovBrowserPolicy.countryNames[site.country] ?? site.country) · \(site.detail)" : site.detail)
                        .font(Typo.caption.weight(.regular))
                        .foregroundStyle(Brand.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: Spacing.xs)
                Text("Log in")
                    .font(Typo.footnote.weight(.semibold))
                    .foregroundStyle(Brand.onTonal)
                    .padding(.horizontal, Spacing.s)
                    .frame(height: 30)
                    .background(Brand.tonal, in: Capsule())
            }
            .padding(.vertical, Spacing.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(site.name), \(site.shortURL)")
        .accessibilityHint(site.detail)
        .disabled(model.setupFailed)
    }

    private var protections: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: "How you're protected")
            VStack(alignment: .leading, spacing: Spacing.s) {
                protection("lock.shield", "Only government sites", "Every other link, tracker and ad is blocked.")
                protection("eye.slash", "Fully private", "No history, cookies or cache are kept after you close it.")
                protection("puzzlepiece.extension", "No add-ons", "No extensions, pop-ups, downloads, camera or microphone.")
                protection("rectangle.dashed.badge.record", "Hidden from screen recording", "Pages are covered while the screen is captured.")
            }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
    }

    private func protection(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(Brand.onTonal)
                .frame(width: 34, height: 34)
                .background(Brand.tonal, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.callout.weight(.semibold)).foregroundStyle(Brand.textPrimary)
                Text(detail).font(Typo.footnote).foregroundStyle(Brand.textSecondary)
            }
        }
    }

    private var appLinkBinding: Binding<Bool> {
        Binding(get: { model.pendingAppLink != nil }, set: { if !$0 { model.pendingAppLink = nil } })
    }

    // MARK: - Page view

    private var addressBar: some View {
        let site = GovBrowserPolicy.site(forHost: model.currentURL?.host)
        return HStack(spacing: Spacing.s) {
            if let site {
                ServiceIcon(name: site.name, domain: site.domain, size: 34)
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Brand.success)
                    Text(model.currentURL?.host ?? "")
                        .font(Typo.footnote.weight(.semibold))
                        .foregroundStyle(Brand.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                Text(site.map { "\($0.name) · \(GovBrowserPolicy.countryNames[$0.country] ?? $0.country) · private" }
                     ?? "Government site · private")
                    .font(.caption2)
                    .foregroundStyle(Brand.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Brand.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(Brand.card, in: Circle())
            }
            .accessibilityLabel("Close Secure Browser")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .contain)
    }

    private var toolbar: some View {
        HStack {
            toolbarButton("chevron.backward", "Back", enabled: model.canGoBack, action: model.goBack)
            toolbarButton("chevron.forward", "Forward", enabled: model.canGoForward, action: model.goForward)
            toolbarButton("house", "Start page", enabled: !model.isOnStartPage, action: model.showStartPage)
            toolbarButton("arrow.clockwise", "Reload", enabled: !model.isOnStartPage, action: model.reload)
            toolbarButton("xmark.circle", "Close and erase", enabled: true) { dismiss() }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.top, Spacing.xs)
        .background(Brand.background.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Divider() }
    }

    private func toolbarButton(_ icon: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .regular))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .foregroundStyle(enabled ? Brand.textPrimary : Brand.textSecondary.opacity(0.5))
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var noticeBanner: some View {
        if let notice = model.notice {
            HStack(alignment: .top, spacing: Spacing.s) {
                Image(systemName: "hand.raised.fill")
                    .foregroundStyle(Brand.danger)
                Text(notice)
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textPrimary)
                Spacer(minLength: 0)
                Button { model.notice = nil } label: {
                    Image(systemName: "xmark").font(.caption.weight(.bold))
                }
                .foregroundStyle(Brand.textSecondary)
                .accessibilityLabel("Dismiss")
            }
            .padding(Spacing.m)
            .floatingGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.xs)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    // MARK: - Actions

    private func submit() {
        if let url = GovBrowserPolicy.url(fromInput: query) {
            searchFocused = false
            model.open(url)
        } else if let first = GovBrowserPolicy.matchingSites(query).first, !query.isEmpty {
            searchFocused = false
            model.open(first.start)
        } else {
            model.notice = "Only government sign-in sites can be opened here."
        }
    }
}

/// A country flag from the asset catalog: 3:2, slightly rounded, with a hairline so white flags stay visible.
struct FlagImage: View {
    let asset: String
    var height: CGFloat = 14

    var body: some View {
        Image(asset)
            .resizable()
            .aspectRatio(3 / 2, contentMode: .fit)
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(Brand.separator, lineWidth: 0.5))
            .accessibilityHidden(true)
    }
}

/// Hosts the session's `WKWebView`.
private struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

#Preview {
    SecureBrowserView()
}
