import SwiftUI

/// Security Settings, grouped as in the design. Only controls that really work are interactive:
/// Face ID lock and Auto-Lock. Features that don't exist yet are listed and marked as such,
/// never shown as a toggle that does nothing.
struct SecuritySettingsView: View {
    @Environment(AppLock.self) private var lock
    @AppStorage(ServiceLogos.enabledKey) private var logosEnabled = true

    var body: some View {
        @Bindable var lock = lock

        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                GroupedSection("Access & Biometrics",
                               footer: AppLock.canAuthenticate ? nil : "Set a passcode in iOS Settings to use Face ID lock.") {
                    SettingsRow(systemImage: "faceid", title: "Face ID") {
                        Toggle("Face ID", isOn: $lock.isEnabled)
                            .labelsHidden()
                            .tint(Brand.success)
                            .disabled(!AppLock.canAuthenticate)
                    }
                    RowDivider()
                    Menu {
                        Picker("Auto-Lock", selection: $lock.autoLock) {
                            ForEach(AppLock.AutoLock.allCases) { option in
                                Text(option.title).tag(option)
                            }
                        }
                    } label: {
                        SettingsRow(systemImage: "lock", title: "Auto-Lock", value: lock.autoLock.title, showsChevron: true)
                    }
                    .buttonStyle(.plain)
                    .disabled(!lock.isEnabled || !AppLock.canAuthenticate)
                    .opacity(lock.isEnabled ? 1 : 0.5)
                }

                GroupedSection("Advanced Security") {
                    NavigationLink {
                        PasskeysView()
                            .concealedWhenCaptured()
                    } label: {
                        SettingsRow(systemImage: "person.badge.key", title: "Passkeys",
                                    subtitle: "Your second sign-in step", showsChevron: true)
                    }
                    .buttonStyle(.plain)
                    RowDivider()
                    NavigationLink {
                        RecoveryCodesView()
                            .concealedWhenCaptured()
                    } label: {
                        SettingsRow(systemImage: "lifepreserver", title: "Recovery Codes",
                                    subtitle: "For when you lose your passkeys", showsChevron: true)
                    }
                    .buttonStyle(.plain)
                    RowDivider()
                    SettingsRow(systemImage: "key.horizontal", title: "Security Keys (FIDO2)", caption: CheckCaption(text: "Not available yet", state: .unavailable))
                    RowDivider()
                    SettingsRow(systemImage: "lock.iphone", title: "Code storage",
                                subtitle: "On this device only, in the iOS Keychain. Never synced.")
                    RowDivider()
                    SettingsRow(systemImage: "checkmark.shield", title: "Device integrity",
                                caption: DeviceIntegrity.isCompromised
                                    ? CheckCaption(text: "Modified iPhone detected: payments are blocked", state: .failed)
                                    : CheckCaption(text: "No jailbreak or code injection found", state: .done))
                    RowDivider()
                    SettingsRow(systemImage: "clock.badge.checkmark", title: "Payment approvals",
                                subtitle: "A newly added iPhone can approve logins at once, payments after 24 hours.")
                }

                GroupedSection("Privacy",
                               footer: "Logos come from logo.dev, which sees the website of each service (for example github.com), never your codes or account names. Downloaded once and kept on this iPhone.") {
                    SettingsRow(systemImage: "photo", title: "Service logos") {
                        Toggle("Service logos", isOn: $logosEnabled)
                            .labelsHidden()
                            .tint(Brand.success)
                    }
                }

                GroupedSection("Notifications",
                               footer: "Push alerts need the approval service, which isn't live yet.") {
                    SettingsRow(systemImage: "bell", title: "Push Alerts for Approvals", caption: CheckCaption(text: "Not available yet", state: .unavailable))
                    RowDivider()
                    SettingsRow(systemImage: "exclamationmark.triangle", title: "Critical Login Warnings", caption: CheckCaption(text: "Not available yet", state: .unavailable))
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.m)
            .padding(.bottom, Spacing.xxl)
        }
        .background(Brand.groupedBackground.ignoresSafeArea())
        .navigationHeader("Security Settings")
    }
}
