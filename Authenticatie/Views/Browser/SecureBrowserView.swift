import SwiftUI
import WebKit

/// Secure Browser: a private, sandboxed browser that opens government sign-in sites only
/// (DigiD, MijnOverheid, Belastingdienst, …). Rules: `GovBrowserPolicy`, session: `SecureBrowserModel`.
struct SecureBrowserView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model = SecureBrowserModel()
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.s), count: 4)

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
        .concealedWhenCaptured()
        .task { await model.prepare() }
        .onDisappear { model.close() }
        .animation(Motion.screen, value: model.isOnStartPage)
        .animation(Motion.screen, value: model.notice)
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
                StatusPill(text: "Private")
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
            if query.isEmpty {
                Image(systemName: "checkmark.shield.fill")
                    .foregroundStyle(Brand.success)
                    .accessibilityLabel("Protected")
            } else {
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
        let sites = GovBrowserPolicy.matchingSites(query)
        return VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(title: "Government sign-in")
            if sites.isEmpty {
                Text("No government site matches “\(query)”. Only the sites below can be opened here.")
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
            }
            LazyVGrid(columns: columns, alignment: .center, spacing: Spacing.m) {
                ForEach(sites.isEmpty ? GovBrowserPolicy.sites : sites) { site in
                    Button {
                        searchFocused = false
                        model.open(site.start)
                    } label: {
                        VStack(spacing: 6) {
                            ServiceIcon(name: site.name, domain: site.domain, size: 54)
                            Text(site.name)
                                .font(Typo.caption.weight(.regular))
                                .foregroundStyle(Brand.textPrimary)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.75)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(site.detail)
                    .disabled(model.setupFailed)
                }
            }
        }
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

    // MARK: - Page view

    private var addressBar: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "lock.fill")
                .font(.footnote)
                .foregroundStyle(Brand.success)
            VStack(alignment: .leading, spacing: 0) {
                Text(model.currentURL?.host ?? "")
                    .font(Typo.footnote.weight(.semibold))
                    .foregroundStyle(Brand.textPrimary)
                    .lineLimit(1)
                Text("Government site · private")
                    .font(.caption2)
                    .foregroundStyle(Brand.textSecondary)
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

/// Hosts the session's `WKWebView`.
private struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

#Preview {
    SecureBrowserView()
}
