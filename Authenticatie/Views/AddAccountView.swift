import SwiftUI

struct AddAccountView: View {
    var onSave: (Account) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var issuer = ""
    @State private var name = ""
    @State private var secret = ""
    @State private var algorithm: OTPAlgorithm = .sha1
    @State private var digits = 6
    @State private var period = 30
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Dienst (bijv. Verificatie.nl)", text: $issuer)
                        .textInputAutocapitalization(.words)
                    TextField("Account of e-mailadres", text: $name)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.emailAddress)
                        .autocorrectionDisabled()
                } header: {
                    Text("Account")
                }

                Section {
                    TextField("Geheime sleutel", text: $secret, axis: .vertical)
                        .font(.body.monospaced())
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                } header: {
                    Text("Sleutel")
                } footer: {
                    Text("De sleutel (Base32) die de website toont als je de QR-code niet kunt scannen.")
                }

                Section("Geavanceerd") {
                    Picker("Algoritme", selection: $algorithm) {
                        ForEach(OTPAlgorithm.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Cijfers", selection: $digits) {
                        ForEach(6...8, id: \.self) { Text("\($0)").tag($0) }
                    }
                    Stepper("Interval: \(period) s", value: $period, in: 15...120, step: 15)
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Handmatig invoeren")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleer") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bewaar", action: save)
                        .disabled(secret.isEmpty || (issuer.isEmpty && name.isEmpty))
                }
            }
        }
    }

    private func save() {
        guard let key = Base32.decode(secret), !key.isEmpty else {
            errorMessage = "Deze sleutel is ongeldig. Controleer of je hem goed hebt overgenomen."
            return
        }
        onSave(Account(
            issuer: issuer.trimmingCharacters(in: .whitespaces),
            name: name.trimmingCharacters(in: .whitespaces),
            secret: key,
            algorithm: algorithm,
            digits: digits,
            period: period
        ))
        dismiss()
    }
}

#Preview {
    AddAccountView { _ in }
}
