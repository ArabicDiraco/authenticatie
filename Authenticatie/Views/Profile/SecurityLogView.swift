import SwiftUI

/// Security Log: the user's audit events from the server as a timeline (date and time on the
/// left, a coloured dot, the event card with its outcome). The design's "Approvals" filter is left
/// out until approvals exist; there are no approval events to show.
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
                    .padding(.vertical, 1)
                }

                if let errorMessage {
                    EmptyCardRow(systemImage: "exclamationmark.circle", text: errorMessage)
                } else if isLoading && events.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(Spacing.xl)
                } else if shown.isEmpty {
                    EmptyCardRow(systemImage: "clock", text: "Nothing to show.")
                } else {
                    VStack(spacing: Spacing.s) {
                        ForEach(shown) { event in
                            TimelineEntry(event: event)
                        }
                    }
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.s)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .navigationHeader("Security Log", subtitle: "All recent authentication events")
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

private struct TimelineEntry: View {
    let event: ActivityEvent

    private var day: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(event.occurredAt) { return "Today" }
        if calendar.isDateInYesterday(event.occurredAt) { return "Yesterday" }
        return event.occurredAt.formatted(.dateTime.month(.abbreviated).day())
    }

    private var dotColor: Color {
        switch event.outcome.tone {
        case .success: Brand.success
        case .danger: Brand.danger
        case .neutral: Brand.textSecondary.opacity(0.6)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(day)
                    .font(Typo.footnote.weight(.semibold))
                    .foregroundStyle(Brand.textPrimary)
                Text(event.occurredAt.formatted(date: .omitted, time: .shortened))
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
            }
            .frame(width: 66, alignment: .trailing)
            .padding(.top, Spacing.s)

            VStack(alignment: .leading, spacing: Spacing.xxs) {
                HStack(spacing: Spacing.xs) {
                    Circle().fill(dotColor).frame(width: 8, height: 8)
                    Text(event.title)
                        .font(Typo.callout.weight(.semibold))
                        .foregroundStyle(Brand.textPrimary)
                }
                Text(event.origin)
                    .font(Typo.footnote)
                    .foregroundStyle(Brand.textSecondary)
                    .padding(.leading, 16)
                StatusTag(text: event.outcome.text, tone: event.outcome.tone)
                    .padding(.leading, 16)
                    .padding(.top, 2)
            }
            .padding(Spacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle(radius: Radius.field)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Outlined filter chip; the selected one gets a dark outline.
struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Typo.footnote.weight(.medium))
                .foregroundStyle(Brand.textPrimary)
                .padding(.horizontal, Spacing.m)
                .frame(height: 32)
                .background(Brand.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(isSelected ? Brand.primary : Brand.separator, lineWidth: isSelected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
