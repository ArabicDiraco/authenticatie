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

/// Hides secret content (codes, approval details) while the screen is recorded, mirrored or
/// AirPlayed, so it can't end up in a recording or on a shared screen.
struct ConcealWhenCaptured: ViewModifier {
    @State private var captured = ConcealWhenCaptured.isCaptured

    static var isCaptured: Bool {
        UIApplication.shared.connectedScenes.contains { ($0 as? UIWindowScene)?.screen.isCaptured == true }
    }

    func body(content: Content) -> some View {
        content
            .redacted(reason: captured ? .placeholder : [])
            .overlay {
                if captured {
                    Label("Hidden while your screen is recorded", systemImage: "eye.slash")
                        .font(Typo.footnote)
                        .foregroundStyle(Brand.textSecondary)
                        .padding(.horizontal, Spacing.xs)
                        .background(Brand.surface)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in
                captured = Self.isCaptured
            }
    }
}

extension View {
    func concealedWhenCaptured() -> some View { modifier(ConcealWhenCaptured()) }
}
