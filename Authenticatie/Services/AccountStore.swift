import Foundation
import Observation

@Observable
final class AccountStore {
    private(set) var accounts: [Account] = []

    init() {
        if let data = KeychainStore.load(.accounts),
           let decoded = try? JSONDecoder().decode([Account].self, from: data) {
            accounts = decoded
        }
    }

    func add(_ account: Account) {
        accounts.append(account)
        persist()
    }

    func update(_ account: Account) {
        guard let index = accounts.firstIndex(where: { $0.id == account.id }) else { return }
        accounts[index] = account
        persist()
    }

    func delete(at offsets: IndexSet) {
        accounts.remove(atOffsets: offsets)
        persist()
    }

    func delete(id: Account.ID) {
        accounts.removeAll { $0.id == id }
        persist()
    }

    func move(from source: IndexSet, to destination: Int) {
        accounts.move(fromOffsets: source, toOffset: destination)
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(accounts) else { return }
        KeychainStore.save(data, for: .accounts)
    }
}
