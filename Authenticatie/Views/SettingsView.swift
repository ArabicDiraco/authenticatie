import SwiftUI

struct SettingsView: View {
    @Environment(AppLock.self) private var lock
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        @Bindable var lock = lock

        NavigationStack {
            Form {
                Section {
                    Toggle("Vergrendelen met Face ID / toegangscode", isOn: $lock.isEnabled)
                        .disabled(!AppLock.canAuthenticate)
                } header: {
                    Text("Beveiliging")
                } footer: {
                    Text("Je codes worden alleen op dit apparaat bewaard, in de iOS-sleutelhanger.")
                }

                Section("Over") {
                    LabeledContent("App", value: "Authenticatié")
                    LabeledContent("Uitgever", value: "Verificatie.nl")
                    LabeledContent("Versie", value: version)
                }
            }
            .navigationTitle("Instellingen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Klaar") { dismiss() }
                }
            }
        }
    }
}
