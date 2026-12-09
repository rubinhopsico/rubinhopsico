import Foundation

@MainActor
final class LibraryViewModel: ObservableObject {
    enum LoadState: Equatable {
        case idle
        case loading(String)
        case loaded
        case failed(String)
    }

    let playlist: Playlist
    @Published private(set) var state: LoadState = .idle
    @Published private(set) var categories: [MediaKind: [MediaCategory]] = [:]
    @Published private(set) var account: AccountInfo?

    private var itemsByKind: [MediaKind: [MediaItem]] = [:]
    private var itemsByCategory: [MediaKind: [String: [MediaItem]]] = [:]
    private var m3uEpisodes: [String: [Episode]] = [:]
    private let client: XtreamClient?

    init(playlist: Playlist) {
        self.playlist = playlist
        client = playlist.kind == .xtream ? try? XtreamClient(playlist: playlist) : nil
    }

    // MARK: Carregamento

    func loadIfNeeded() async {
        if state == .idle { await load(forceRefresh: false) }
    }

    func load(forceRefresh: Bool) async {
        state = .loading("Conectando…")
        do {
            switch playlist.kind {
            case .xtream: try await loadXtream()
            case .m3u: try await loadM3U(forceRefresh: forceRefresh)
            }
            if itemsByKind.values.allSatisfy(\.isEmpty) { throw IPTVError.emptyPlaylist }
            state = .loaded
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    private func loadXtream() async throws {
        guard let client else { throw IPTVError.invalidServer }
        account = try await client.authenticate()
        state = .loading("Carregando canais, filmes e séries…")

        async let liveCats = try? client.categories(for: .live)
        async let movieCats = try? client.categories(for: .movie)
        async let seriesCats = try? client.categories(for: .series)
        async let live = try? client.liveStreams()
        async let movies = try? client.movies()
        async let series = try? client.series()

        let cats: [MediaKind: [MediaCategory]] = [
            .live: await liveCats ?? [],
            .movie: await movieCats ?? [],
            .series: await seriesCats ?? [],
        ]
        let items: [MediaKind: [MediaItem]] = [
            .live: await live ?? [],
            .movie: await movies ?? [],
            .series: await series ?? [],
        ]
        apply(items: items, categories: cats)
    }

    private func loadM3U(forceRefresh: Bool) async throws {
        let text = playlist.m3uURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text), url.scheme != nil else { throw IPTVError.invalidURL }

        var data: Data? = forceRefresh ? nil : M3UCache.load(for: playlist.id)
        if data == nil {
            state = .loading("Baixando lista…")
            let downloaded = try await Network.data(from: url)
            M3UCache.save(downloaded, for: playlist.id)
            data = downloaded
        }
        state = .loading("Organizando conteúdo…")
        let raw = data ?? Data()
        let result = await Task.detached(priority: .userInitiated) { () -> M3UResult in
            let content = String(data: raw, encoding: .utf8) ?? String(decoding: raw, as: UTF8.self)
            return M3UParser.parse(content)
        }.value

        m3uEpisodes = result.seriesEpisodes
        apply(items: result.items, categories: result.categories)
    }

    private func apply(items: [MediaKind: [MediaItem]], categories cats: [MediaKind: [MediaCategory]]) {
        itemsByKind = items
        var byCategory: [MediaKind: [String: [MediaItem]]] = [:]
        var finalCats: [MediaKind: [MediaCategory]] = [:]

        for kind in MediaKind.allCases {
            let list = items[kind] ?? []
            let grouped = Dictionary(grouping: list, by: \.categoryID)
            byCategory[kind] = grouped

            var kindCats = (cats[kind] ?? []).map { category -> MediaCategory in
                var copy = category
                copy.count = grouped[category.id]?.count ?? 0
                return copy
            }.filter { $0.count > 0 }

            // Itens cuja categoria não veio na lista de categorias.
            let known = Set(kindCats.map(\.id))
            let orphans = grouped.keys.filter { !known.contains($0) }
            for id in orphans.sorted() {
                kindCats.append(MediaCategory(id: id, name: id.isEmpty ? "Sem categoria" : "Outros (\(id))",
                                              count: grouped[id]?.count ?? 0))
            }
            if !list.isEmpty {
                kindCats.insert(MediaCategory(id: MediaCategory.allID, name: "Todos", count: list.count), at: 0)
            }
            finalCats[kind] = kindCats
        }
        itemsByCategory = byCategory
        categories = finalCats
    }

    // MARK: Consultas

    func items(kind: MediaKind, categoryID: String) -> [MediaItem] {
        if categoryID == MediaCategory.allID { return itemsByKind[kind] ?? [] }
        return itemsByCategory[kind]?[categoryID] ?? []
    }

    func count(of kind: MediaKind) -> Int {
        itemsByKind[kind]?.count ?? 0
    }

    func search(_ query: String, kind: MediaKind, limit: Int = 100) -> [MediaItem] {
        let term = query.trimmingCharacters(in: .whitespaces)
        guard term.count >= 2 else { return [] }
        var results: [MediaItem] = []
        for item in itemsByKind[kind] ?? [] where item.name.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil {
            results.append(item)
            if results.count >= limit { break }
        }
        return results
    }

    func seriesDetails(for item: MediaItem) async throws -> SeriesDetails {
        if let client, playlist.kind == .xtream {
            var details = try await client.seriesDetails(seriesID: item.remoteID)
            if details.plot == nil { details.plot = item.plot }
            if details.cover == nil { details.cover = item.logo }
            return details
        }
        return SeriesDetails(plot: item.plot, genre: nil, cast: nil, releaseDate: nil, rating: nil,
                             cover: item.logo, episodes: m3uEpisodes[item.id] ?? [])
    }

    func movieDetails(for item: MediaItem) async -> MovieDetails? {
        guard let client, playlist.kind == .xtream else { return nil }
        return try? await client.movieDetails(movieID: item.remoteID)
    }
}
