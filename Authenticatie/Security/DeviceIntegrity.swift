import Foundation
import MachO
import SwiftUI
import UIKit

/// Jailbreak / instrumentation heuristics (OWASP MASVS-RESILIENCE), as banking apps use them.
///
/// Honest limits: these are local checks a skilled attacker can hide from. They raise the bar and
/// stop payment approvals on an obviously modified iPhone; they are NOT proof that a device is safe.
/// Server-side enforcement needs App Attest (paid Apple team).
enum DeviceIntegrity {
    enum Finding: String, CaseIterable {
        case jailbreakFiles = "Jailbreak files present"
        case sandboxEscape = "App sandbox can be bypassed"
        case hookingLibrary = "Code-injection library loaded"
    }

    /// Checked once per launch (the checks touch the file system).
    static let findings: [Finding] = {
        #if targetEnvironment(simulator)
        return []
        #else
        var found: [Finding] = []
        if hasJailbreakFiles() { found.append(.jailbreakFiles) }
        if canWriteOutsideSandbox() { found.append(.sandboxEscape) }
        if hasHookingLibrary() { found.append(.hookingLibrary) }
        return found
        #endif
    }()

    static var isCompromised: Bool { !findings.isEmpty }

    /// Paths of rootful and rootless jailbreaks and common tooling.
    static let suspiciousPaths = [
        "/Applications/Cydia.app", "/Applications/Sileo.app", "/Applications/Zebra.app",
        "/Library/MobileSubstrate/MobileSubstrate.dylib", "/usr/lib/libsubstitute.dylib",
        "/usr/lib/TweakInject", "/etc/apt", "/private/var/lib/apt", "/usr/sbin/sshd", "/bin/bash",
        "/var/jb", "/private/preboot/jb", "/var/binpack", "/usr/sbin/frida-server", "/usr/lib/frida",
    ]

    /// Library names of hooking frameworks (Substrate, Substitute, libhooker, ElleKit, Frida, Cycript).
    static let suspiciousLibraries = ["mobilesubstrate", "substrateloader", "substitute", "libhooker", "ellekit",
                                      "frida", "cycript", "sslkillswitch", "tweakinject"]

    private static func hasJailbreakFiles() -> Bool {
        suspiciousPaths.contains { FileManager.default.fileExists(atPath: $0) }
    }

    private static func canWriteOutsideSandbox() -> Bool {
        let path = "/private/authentic-integrity-\(UUID().uuidString)"
        do {
            try "x".write(toFile: path, atomically: true, encoding: .utf8)
            try? FileManager.default.removeItem(atPath: path)
            return true
        } catch {
            return false
        }
    }

    private static func hasHookingLibrary() -> Bool {
        (0..<_dyld_image_count()).contains { index in
            guard let raw = _dyld_get_image_name(index) else { return false }
            return isSuspiciousLibrary(String(cString: raw))
        }
    }

    static func isSuspiciousLibrary(_ path: String) -> Bool {
        let name = path.lowercased()
        return suspiciousLibraries.contains { name.contains($0) }
    }
}

/// Knows whether the screen is being recorded, mirrored or AirPlayed. One shared instance, so
/// every screen agrees. Checks three ways, because no single signal is reliable on every iOS
/// version: the capture notification, the scene's capture trait (iOS 17+) and a once-a-second
/// check while the app is active (a missed notification is then corrected within a second).
@MainActor @Observable
final class ScreenCaptureMonitor {
    static let shared = ScreenCaptureMonitor()

    private(set) var isCaptured = ScreenCaptureMonitor.currentlyCaptured()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private init() {
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            UIScreen.capturedDidChangeNotification,
            UIApplication.didBecomeActiveNotification,
            UIApplication.willEnterForegroundNotification,
        ]
        observers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { ScreenCaptureMonitor.shared.refresh() }
            }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { ScreenCaptureMonitor.shared.refresh() }
        }
    }

    func refresh() {
        let now = Self.currentlyCaptured()
        if now != isCaptured { isCaptured = now }
    }

    static func currentlyCaptured() -> Bool {
        UIApplication.shared.connectedScenes.contains { scene in
            guard let windowScene = scene as? UIWindowScene else { return false }
            if windowScene.traitCollection.sceneCaptureState == .active { return true }
            if windowScene.windows.contains(where: { $0.traitCollection.sceneCaptureState == .active }) { return true }
            return windowScene.screen.isCaptured
        }
    }
}

/// Hides the app's content while the screen is recorded, mirrored or AirPlayed, so codes,
/// approvals, documents and personal details can't end up in a recording or on a shared screen.
/// Applied once at the root of the app; sheets and full-screen covers inherit it. A nested use
/// only redacts, so the notice shows once per screen. A sheet's root passes `ownScreen: true` to
/// show the notice on top of itself, since the sheet covers the root's notice.
struct ConcealWhenCaptured: ViewModifier {
    var ownScreen = false
    @State private var monitor = ScreenCaptureMonitor.shared
    @Environment(\.concealedForCapture) private var inherited
    private var alreadyConcealed: Bool { inherited && !ownScreen }

    func body(content: Content) -> some View {
        let captured = monitor.isCaptured
        content
            .redacted(reason: captured ? .placeholder : [])
            .allowsHitTesting(!captured)
            .environment(\.concealedForCapture, captured || alreadyConcealed)
            .overlay(alignment: .center) {
                // One notice per screen: a nested use inside hidden content only redacts.
                if captured && !alreadyConcealed {
                    Label("Hidden while your screen is recorded", systemImage: "eye.slash")
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.textSecondary)
                        .padding(.horizontal, Spacing.m)
                        .padding(.vertical, Spacing.s)
                        .floatingGlass(in: Capsule())
                }
            }
    }
}

private struct ConcealedForCaptureKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// True inside content that a `ConcealWhenCaptured` above it is already hiding.
    var concealedForCapture: Bool {
        get { self[ConcealedForCaptureKey.self] }
        set { self[ConcealedForCaptureKey.self] = newValue }
    }
}

extension View {
    /// Hides this content while the screen is recorded or mirrored. `ownScreen`: this is the root
    /// of a sheet or cover, which shows its own notice.
    func concealedWhenCaptured(ownScreen: Bool = false) -> some View {
        modifier(ConcealWhenCaptured(ownScreen: ownScreen))
    }
}
