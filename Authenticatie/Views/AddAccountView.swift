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
                    TextField("Service (e.g. Arabic Diraco)", text: $issuer)
                        .textInputAutocapitalization(.words)
                    TextField("Account or email address", text: $name)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.emailAddress)
                        .autocorrectionDisabled()
                } header: {
                    Text("Account")
                }

                Section {
                    TextField("Setup key", text: $secret, axis: .vertical)
                        .font(.body.monospaced())
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                } header: {
                    Text("Key")
                } footer: {
                    Text("The key (Base32) the website shows when you can't scan the QR code.")
                }

                Section("Advanced") {
                    Picker("Algorithm", selection: $algorithm) {
                        ForEach(OTPAlgorithm.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Digits", selection: $digits) {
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
            .navigationTitle("Enter setup key")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(secret.isEmpty || (issuer.isEmpty && name.isEmpty))
                }
            }
        }
    }

    private func save() {
        guard let key = Base32.decode(secret), !key.isEmpty else {
            errorMessage = "This key isn't valid. Check that you copied it correctly."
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
