import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(AccountStore.self) private var store
    @State private var showingScanner = false
    @State private var showingManualEntry = false
    @State private var showingSettings = false
    @State private var copiedMessage: String?
    @State private var selectedAccount: Account?

    var body: some View {
        NavigationStack {
            Group {
                if store.accounts.isEmpty {
                    emptyState
                } else {
                    accountList
                }
            }
            .navigationTitle("Authenticatié")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingSettings = true
                    } label: {
                        Label("Instellingen", systemImage: "gearshape")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    addMenu
                }
                if !store.accounts.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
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
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .overlay(alignment: .bottom) {
                if let copiedMessage {
                    Text(copiedMessage)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.thinMaterial, in: Capsule())
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.3), value: copiedMessage)
        }
    }

    private var accountList: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            List {
                ForEach(store.accounts) { account in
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
                .onDelete(perform: store.delete)
                .onMove(perform: store.move)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Nog geen accounts", systemImage: "lock.shield")
        } description: {
            Text("Scan de QR-code die een website toont bij het instellen van tweestapsverificatie, of voer de sleutel handmatig in.")
        } actions: {
            Button("QR-code scannen") { showingScanner = true }
                .buttonStyle(.borderedProminent)
            Button("Handmatig invoeren") { showingManualEntry = true }
        }
    }

    private var addMenu: some View {
        Menu {
            Button {
                showingScanner = true
            } label: {
                Label("QR-code scannen", systemImage: "qrcode.viewfinder")
            }
            Button {
                showingManualEntry = true
            } label: {
                Label("Handmatig invoeren", systemImage: "keyboard")
            }
        } label: {
            Label("Account toevoegen", systemImage: "plus")
        }
    }

    private func copy(_ code: String, for account: Account) {
        UIPasteboard.general.setItems(
            [[UIPasteboard.typeAutomatic: code]],
            options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(60)]
        )
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        copiedMessage = "Code voor \(account.displayTitle) gekopieerd"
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
