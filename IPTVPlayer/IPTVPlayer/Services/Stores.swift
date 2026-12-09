import Foundation
import Security

/// Guarda dados sensíveis (usuário/senha das listas) no Keychain do iPhone.
enum Keychain {
    private static let service = "com.rubinho.iptvplayer"

    static func save(_ data: Data, account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(attributes as CFDictionary, nil)
    }

    static func load(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }
}

@MainActor
final class PlaylistStore: ObservableObject {
    @Published private(set) var playlists: [Playlist] = []

    private let account = "playlists"

    init() {
        if let data = Keychain.load(account: account),
           let saved = try? JSONDecoder().decode([Playlist].self, from: data) {
            playlists = saved
        }
    }

    func upsert(_ playlist: Playlist) {
        if let index = playlists.firstIndex(where: { $0.id == playlist.id }) {
            playlists[index] = playlist
        } else {
            playlists.append(playlist)
        }
        persist()
    }

    func delete(at offsets: IndexSet) {
        for index in offsets {
            M3UCache.remove(for: playlists[index].id)
            FavoritesStore.removeAll(for: playlists[index].id)
        }
        playlists.remove(atOffsets: offsets)
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(playlists) {
            Keychain.save(data, account: account)
        }
    }
}

/// Cópia local da lista M3U, para abrir rápido sem baixar tudo de novo.
enum M3UCache {
    private static func fileURL(for id: UUID) -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("playlist-\(id.uuidString).m3u")
    }

    static func load(for id: UUID) -> Data? {
        try? Data(contentsOf: fileURL(for: id))
    }

    static func save(_ data: Data, for id: UUID) {
        try? data.write(to: fileURL(for: id), options: .atomic)
    }

    static func remove(for id: UUID) {
        try? FileManager.default.removeItem(at: fileURL(for: id))
    }
}

@MainActor
final class FavoritesStore: ObservableObject {
    @Published private(set) var items: [MediaItem] = []
    private let key: String

    init(playlistID: UUID) {
        key = FavoritesStore.key(for: playlistID)
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([MediaItem].self, from: data) {
            items = saved
        }
    }

    nonisolated static func key(for id: UUID) -> String { "favorites-\(id.uuidString)" }

    nonisolated static func removeAll(for id: UUID) {
        UserDefaults.standard.removeObject(forKey: key(for: id))
    }

    func contains(_ item: MediaItem) -> Bool {
        items.contains { $0.id == item.id }
    }

    func toggle(_ item: MediaItem) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items.remove(at: index)
        } else {
            items.insert(item, at: 0)
        }
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
