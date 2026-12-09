import Foundation

// MARK: - Playlist (dados de acesso salvos pelo usuário)

enum PlaylistKind: String, Codable, CaseIterable, Identifiable {
    case xtream
    case m3u

    var id: String { rawValue }

    var title: String {
        switch self {
        case .xtream: return "Usuário e senha"
        case .m3u: return "Link M3U"
        }
    }
}

struct Playlist: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var kind: PlaylistKind
    var server: String = ""
    var username: String = ""
    var password: String = ""
    var m3uURL: String = ""

    var subtitle: String {
        switch kind {
        case .xtream: return "\(username) @ \(server)"
        case .m3u: return m3uURL
        }
    }
}

// MARK: - Conteúdo

enum MediaKind: String, Codable, CaseIterable, Identifiable {
    case live
    case movie
    case series

    var id: String { rawValue }

    var title: String {
        switch self {
        case .live: return "Ao vivo"
        case .movie: return "Filmes"
        case .series: return "Séries"
        }
    }

    var systemImage: String {
        switch self {
        case .live: return "tv"
        case .movie: return "film"
        case .series: return "play.rectangle.on.rectangle"
        }
    }
}

struct MediaCategory: Identifiable, Hashable {
    static let allID = "__all__"

    let id: String
    let name: String
    var count: Int = 0
}

struct MediaItem: Identifiable, Hashable, Codable {
    /// Identificador único dentro da lista (tipo + id do servidor).
    let id: String
    /// Id do item no servidor Xtream (stream_id, series_id) ou índice na lista M3U.
    let remoteID: String
    let name: String
    let logo: URL?
    let categoryID: String
    let kind: MediaKind
    /// URL para tocar (canais e filmes). Séries do Xtream não têm, os episódios são buscados depois.
    let streamURL: URL?
    let containerExtension: String?
    let rating: String?
    let plot: String?
}

struct Episode: Identifiable, Hashable {
    let id: String
    let season: Int
    let number: Int
    let title: String
    let url: URL?
    let image: URL?
    let plot: String?
    let duration: String?
}

struct SeriesDetails {
    var plot: String?
    var genre: String?
    var cast: String?
    var releaseDate: String?
    var rating: String?
    var cover: URL?
    var episodes: [Episode]

    var seasons: [Int] {
        Array(Set(episodes.map(\.season))).sorted()
    }
}

struct MovieDetails {
    var plot: String?
    var genre: String?
    var cast: String?
    var director: String?
    var releaseDate: String?
    var duration: String?
    var rating: String?
    var poster: URL?
}

struct AccountInfo {
    var status: String?
    var expiration: Date?
    var maxConnections: String?
    var activeConnections: String?
    var isTrial: Bool
}

/// Algo que o player consegue tocar.
struct PlayableItem: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let url: URL
}
