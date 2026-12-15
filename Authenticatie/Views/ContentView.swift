import SwiftUI
import UIKit

/// Authenticator tab: search, one card per account, add by QR code or setup key.
struct ContentView: View {
    @Environment(AccountStore.self) private var store
    @State private var showingScanner = false
    @State private var showingManualEntry = false
    @State private var copiedMessage: String?
    @State private var selectedAccount: Account?
    @State private var query = ""

    private var filtered: [Account] {
        let needle = query.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return store.accounts }
        return store.accounts.filter {
            $0.issuer.localizedCaseInsensitiveContains(needle) || $0.name.localizedCaseInsensitiveContains(needle)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.accounts.isEmpty {
                    emptyState
                } else {
                    accountList
                }
            }
            .background(Brand.background.ignoresSafeArea())
            .navigationTitle("Authenticator")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    addMenu { Image(systemName: "plus").accessibilityLabel("Add account") }
                }
                if !store.accounts.isEmpty && query.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        EditButton()
                    }
                }
            }
            .sheet(isPresented: $showingScanner) {
                ScannerSheet { account in
                    store.add(account)
                }
            }
            .sheet(isPresented: $showingManualEntry) {
                AddAccountView { account in
                    store.add(account)
                }
            }
            .sheet(item: $selectedAccount) { account in
                AccountDetailView(account: account)
            }
            .overlay(alignment: .bottom) {
                if let copiedMessage {
                    Label(copiedMessage, systemImage: "checkmark.circle.fill")
                        .font(Typo.callout.weight(.semibold))
                        .foregroundStyle(Brand.textPrimary)
                        .symbolRenderingMode(.multicolor)
                        .padding(.horizontal, Spacing.m)
                        .padding(.vertical, Spacing.s)
                        .floatingGlass(in: Capsule())
                        .padding(.bottom, Spacing.xl)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(Motion.pop, value: copiedMessage)
        }
    }

    private var accountList: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            List {
                SearchField(text: $query, prompt: "Search accounts")
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)

                ForEach(filtered) { account in
                    AccountCard(
                        account: account,
                        date: timeline.date,
                        onCopy: { copy(account.code(at: timeline.date), for: account) },
                        onOpen: { selectedAccount = account }
                    )
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
                // Reordering and swipe-delete only on the full, unfiltered list.
                .onDelete(perform: query.isEmpty ? deleteAccounts : nil)
                .onMove(perform: query.isEmpty ? moveAccounts : nil)

                if filtered.isEmpty {
                    Text("No accounts match “\(query)”.")
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.textSecondary)
                        .frame(maxWidth: .infinity)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }

                addMenu {
                    Label("Add account", systemImage: "plus")
                        .font(Typo.headline)
                        .foregroundStyle(Brand.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: Size.buttonHeight)
                        .background(Brand.surfaceMuted, in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
                }
                .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 24, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }

    private var emptyState: some View {
        VStack(spacing: Spacing.m) {
            Spacer()
            IconTile(systemImage: "qrcode.viewfinder", size: 64)
            Text("No accounts yet")
                .font(Typo.title2)
                .foregroundStyle(Brand.textPrimary)
            Text("Scan the QR code a website shows when you turn on two-step verification, or enter the setup key.")
                .font(Typo.callout)
                .foregroundStyle(Brand.textSecondary)
                .multilineTextAlignment(.center)
            Spacer()
            PillButton(title: "Scan QR code", systemImage: "qrcode.viewfinder") { showingScanner = true }
            PillButton(title: "Enter setup key manually", style: .secondary) { showingManualEntry = true }
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.bottom, Spacing.l)
    }

    private func deleteAccounts(at offsets: IndexSet) { store.delete(at: offsets) }
    private func moveAccounts(from source: IndexSet, to destination: Int) { store.move(from: source, to: destination) }

    private func addMenu<MenuLabel: View>(@ViewBuilder label: () -> MenuLabel) -> some View {
        Menu {
            Button {
                showingScanner = true
            } label: {
                Label("Scan QR code", systemImage: "qrcode.viewfinder")
            }
            Button {
                showingManualEntry = true
            } label: {
                Label("Enter setup key", systemImage: "keyboard")
            }
        } label: {
            label()
        }
    }

    private func copy(_ code: String, for account: Account) {
        UIPasteboard.general.setItems(
            [[UIPasteboard.typeAutomatic: code]],
            options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(60)]
        )
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        copiedMessage = "Code for \(account.displayTitle) copied"
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copiedMessage = nil
        }
    }
}

#Preview {
    ContentView()
        .environment(AccountStore())
        .environment(AppLock())
        .environment(AuthSession())
}
