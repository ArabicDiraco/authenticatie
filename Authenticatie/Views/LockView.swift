import SwiftUI

struct LockView: View {
    @Environment(AppLock.self) private var lock

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.regularMaterial)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(Color.accentColor)
                Text("Authenticatié")
                    .font(.title.bold())
                Text("Verificatie.nl")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if lock.isLocked {
                    Button {
                        lock.unlock()
                    } label: {
                        Label("Ontgrendelen", systemImage: "faceid")
                            .padding(.horizontal, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.top, 12)
                    .disabled(lock.isAuthenticating)
                }
            }
        }
    }
}
