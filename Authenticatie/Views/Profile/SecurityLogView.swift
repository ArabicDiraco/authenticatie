import SwiftUI

/// The user's security log from the server, with filter chips.
struct SecurityLogView: View {
    @Environment(AuthSession.self) private var session

    @State private var events: [ActivityEvent] = []
    @State private var filter: ActivityEvent.Category = .all
    @State private var isLoading = true
    @State private var errorMessage: String?

    private var shown: [ActivityEvent] {
        filter == .all ? events : events.filter { $0.category == filter }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.xs) {
                        ForEach(ActivityEvent.Category.allCases) { category in
                            FilterChip(title: category.rawValue, isSelected: filter == category) {
                                filter = category
                            }
                        }
                    }
                }

                if let errorMessage {
                    EmptyCardRow(systemImage: "exclamationmark.circle", text: errorMessage)
                } else if isLoading && events.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(Spacing.xl)
                } else if shown.isEmpty {
                    EmptyCardRow(systemImage: "clock", text: "Nothing to show.")
                } else {
                    VStack(spacing: 0) {
                        ForEach(shown) { event in
                            ActivityRow(event: event)
                            if event.id != shown.last?.id { Divider().overlay(Brand.separator) }
                        }
                    }
                    .padding(.horizontal, Spacing.m)
                    .cardStyle()
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Brand.background.ignoresSafeArea())
        .navigationTitle("Security log")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            events = try await AccountSecurityAPI(session: session).activity(limit: 200)
            errorMessage = nil
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? EmailAuthError.server.errorDescription
        }
    }
}

struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Typo.footnote.weight(.semibold))
                .foregroundStyle(isSelected ? Brand.onPrimary : Brand.textPrimary)
                .padding(.horizontal, Spacing.m)
                .frame(height: 34)
                .background(isSelected ? Brand.primary : Brand.surfaceMuted, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
