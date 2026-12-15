import SwiftUI
import UIKit

/// Opened with the ↗ button on a card: large code, copy, rename and delete.
struct AccountDetailView: View {
    let account: Account

    @Environment(AccountStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var issuer: String
    @State private var name: String
    @State private var confirmingDelete = false
    @State private var copied = false

    init(account: Account) {
        self.account = account
        _issuer = State(initialValue: account.issuer)
        _name = State(initialValue: account.name)
    }

    private var hasChanges: Bool {
        issuer.trimmingCharacters(in: .whitespaces) != account.issuer
            || name.trimmingCharacters(in: .whitespaces) != account.name
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TimelineView(.periodic(from: .now, by: 1)) { timeline in
                        let remaining = account.secondsRemaining(at: timeline.date)
                        VStack(spacing: 16) {
                            ServiceIcon(name: issuer.isEmpty ? name : issuer, size: 64)
                            Text(account.code(at: timeline.date))
                                .font(.system(size: 44, weight: .semibold).monospacedDigit())
                                .kerning(4)
                                .contentTransition(.numericText())
                            CountdownRing(remaining: remaining, period: account.period, isExpiring: remaining <= 5)
                            Button {
                                copy(account.code(at: timeline.date))
                            } label: {
                                Label(copied ? "Gekopieerd" : "Kopieer code",
                                      systemImage: copied ? "checkmark" : "doc.on.doc")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                }

                Section("Gegevens") {
                    TextField("Dienst", text: $issuer)
                        .textInputAutocapitalization(.words)
                    TextField("Account of e-mailadres", text: $name)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section {
                    LabeledContent("Algoritme", value: account.algorithm.rawValue)
                    LabeledContent("Cijfers", value: "\(account.digits)")
                    LabeledContent("Interval", value: "\(account.period) s")
                }

                Section {
                    Button("Account verwijderen", role: .destructive) {
                        confirmingDelete = true
                    }
                } footer: {
                    Text("Zet eerst tweestapsverificatie uit bij de dienst zelf, anders kun je daar mogelijk niet meer inloggen.")
                }
            }
            .navigationTitle(account.displayTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Sluit") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bewaar", action: save)
                        .disabled(!hasChanges || (issuer.isEmpty && name.isEmpty))
                }
            }
            .confirmationDialog("\(account.displayTitle) verwijderen?",
                                isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Verwijder", role: .destructive) {
                    store.delete(id: account.id)
                    dismiss()
                }
            } message: {
                Text("De sleutel wordt van dit apparaat gewist. Dit kan niet ongedaan worden gemaakt.")
            }
        }
    }

    private func save() {
        var updated = account
        updated.issuer = issuer.trimmingCharacters(in: .whitespaces)
        updated.name = name.trimmingCharacters(in: .whitespaces)
        store.update(updated)
        dismiss()
    }

    private func copy(_ code: String) {
        UIPasteboard.general.setItems(
            [[UIPasteboard.typeAutomatic: code]],
            options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(60)]
        )
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}
