import Foundation

enum IPTVError: LocalizedError {
    case invalidServer
    case invalidURL
    case invalidCredentials
    case accountInactive(String)
    case emptyPlaylist
    case server(Int)

    var errorDescription: String? {
        switch self {
        case .invalidServer: return "Endereço do servidor inválido. Exemplo: http://servidor.com:8080"
        case .invalidURL: return "Link da lista inválido."
        case .invalidCredentials: return "Usuário ou senha incorretos."
        case .accountInactive(let status): return "Conta não está ativa (status: \(status))."
        case .emptyPlaylist: return "A lista não tem nenhum canal ou conteúdo."
        case .server(let code): return "O servidor respondeu com erro \(code)."
        }
    }
}

enum Network {
    static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 45
        config.timeoutIntervalForResource = 300
        config.httpAdditionalHeaders = ["User-Agent": "IPTVPlayer/1.0 (iOS)"]
        return URLSession(configuration: config)
    }()

    static func data(from url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw IPTVError.server(http.statusCode)
        }
        return data
    }
}

/// Cliente da API Xtream Codes (player_api.php), usada pela maioria dos provedores IPTV.
struct XtreamClient {
    let baseURL: URL
    let username: String
    let password: String

    init(playlist: Playlist) throws {
        guard let base = XtreamClient.normalize(server: playlist.server) else {
            throw IPTVError.invalidServer
        }
        baseURL = base
        username = playlist.username.trimmingCharacters(in: .whitespacesAndNewlines)
        password = playlist.password.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Aceita "servidor.com:8080", "http://servidor.com:8080/" ou até o link completo do player_api.php.
    static func normalize(server: String) -> URL? {
        var text = server.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.lowercased().hasPrefix("http://") && !text.lowercased().hasPrefix("https://") {
            text = "http://" + text
        }
        guard var components = URLComponents(string: text), components.host != nil else { return nil }
        components.query = nil
        components.fragment = nil
        var path = components.path
        for suffix in ["/player_api.php", "/get.php", "/c/"] where path.lowercased().hasSuffix(suffix) {
            path = String(path.dropLast(suffix.count))
        }
        while path.hasSuffix("/") { path.removeLast() }
        components.path = path
        return components.url
    }

    // MARK: Requisições

    private func apiURL(action: String?, extra: [URLQueryItem] = []) -> URL {
        var components = URLComponents(url: baseURL.appendingPathComponent("player_api.php"), resolvingAgainstBaseURL: false)!
        var items = [URLQueryItem(name: "username", value: username), URLQueryItem(name: "password", value: password)]
        if let action { items.append(URLQueryItem(name: "action", value: action)) }
        components.queryItems = items + extra
        return components.url!
    }

    private func get<T: Decodable>(_ type: T.Type, action: String?, extra: [URLQueryItem] = []) async throws -> T {
        let data = try await Network.data(from: apiURL(action: action, extra: extra))
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: data)
    }

    /// Lista de objetos; ignora itens malformados e trata respostas vazias/estranhas como lista vazia.
    private func list<T: Decodable>(_ type: T.Type, action: String) async throws -> [T] {
        let data = try await Network.data(from: apiURL(action: action))
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        if let items = try? decoder.decode([Lossy<T>].self, from: data) {
            return items.compactMap(\.value)
        }
        // Alguns servidores devolvem um objeto {"0": {...}, "1": {...}}.
        if let dict = try? decoder.decode([String: Lossy<T>].self, from: data) {
            return dict.sorted { (Int($0.key) ?? 0) < (Int($1.key) ?? 0) }.compactMap { $0.value.value }
        }
        return []
    }

    func authenticate() async throws -> AccountInfo {
        let response: XAuthResponse
        do {
            response = try await get(XAuthResponse.self, action: nil)
        } catch IPTVError.server(let code) where code == 401 || code == 403 {
            throw IPTVError.invalidCredentials
        } catch is DecodingError {
            throw IPTVError.invalidCredentials
        }
        guard let user = response.userInfo, user.auth.text == "1" else {
            throw IPTVError.invalidCredentials
        }
        let status = user.status.text
        if let status, status.lowercased() != "active" {
            throw IPTVError.accountInactive(status)
        }
        var expiration: Date?
        if let raw = user.expDate.text, let seconds = TimeInterval(raw) {
            expiration = Date(timeIntervalSince1970: seconds)
        }
        return AccountInfo(
            status: status,
            expiration: expiration,
            maxConnections: user.maxConnections.text,
            activeConnections: user.activeCons.text,
            isTrial: user.isTrial.text == "1"
        )
    }

    func categories(for kind: MediaKind) async throws -> [MediaCategory] {
        let action: String
        switch kind {
        case .live: action = "get_live_categories"
        case .movie: action = "get_vod_categories"
        case .series: action = "get_series_categories"
        }
        return try await list(XCategory.self, action: action).compactMap { category in
            guard let id = category.categoryId.text else { return nil }
            return MediaCategory(id: id, name: category.categoryName.text ?? "Sem nome")
        }
    }

    func liveStreams() async throws -> [MediaItem] {
        try await list(XStream.self, action: "get_live_streams").compactMap { stream in
            guard let id = stream.streamId.text else { return nil }
            return MediaItem(
                id: "live-\(id)",
                remoteID: id,
                name: stream.name.text ?? "Canal \(id)",
                logo: stream.streamIcon.text.flatMap { URL(string: $0) },
                categoryID: stream.categoryId.text ?? "",
                kind: .live,
                streamURL: streamURL(type: "live", id: id, ext: "m3u8"),
                containerExtension: "m3u8",
                rating: nil,
                plot: nil
            )
        }
    }

    func movies() async throws -> [MediaItem] {
        try await list(XStream.self, action: "get_vod_streams").compactMap { stream in
            guard let id = stream.streamId.text else { return nil }
            let ext = stream.containerExtension.text ?? "mp4"
            return MediaItem(
                id: "movie-\(id)",
                remoteID: id,
                name: stream.name.text ?? "Filme \(id)",
                logo: stream.streamIcon.text.flatMap { URL(string: $0) },
                categoryID: stream.categoryId.text ?? "",
                kind: .movie,
                streamURL: streamURL(type: "movie", id: id, ext: ext),
                containerExtension: ext,
                rating: stream.rating.text,
                plot: nil
            )
        }
    }

    func series() async throws -> [MediaItem] {
        try await list(XSeries.self, action: "get_series").compactMap { series in
            guard let id = series.seriesId.text else { return nil }
            return MediaItem(
                id: "series-\(id)",
                remoteID: id,
                name: series.name.text ?? "Série \(id)",
                logo: series.cover.text.flatMap { URL(string: $0) },
                categoryID: series.categoryId.text ?? "",
                kind: .series,
                streamURL: nil,
                containerExtension: nil,
                rating: series.rating.text,
                plot: series.plot.text
            )
        }
    }

    func seriesDetails(seriesID: String) async throws -> SeriesDetails {
        let response = try await get(XSeriesInfoResponse.self, action: "get_series_info",
                                     extra: [URLQueryItem(name: "series_id", value: seriesID)])
        let episodes: [Episode] = response.episodes.compactMap { episode in
            guard let id = episode.id.text else { return nil }
            let ext = episode.containerExtension.text ?? "mp4"
            let info = episode.info?.value
            return Episode(
                id: id,
                season: Int(episode.season.text ?? "") ?? episode.seasonFallback ?? 1,
                number: Int(episode.episodeNum.text ?? "") ?? 0,
                title: episode.title.text ?? "Episódio",
                url: streamURL(type: "series", id: id, ext: ext),
                image: info?.movieImage.text.flatMap { URL(string: $0) },
                plot: info?.plot.text,
                duration: info?.duration.text
            )
        }
        .sorted { ($0.season, $0.number) < ($1.season, $1.number) }

        let info = response.info
        return SeriesDetails(
            plot: info?.plot.text,
            genre: info?.genre.text,
            cast: info?.cast.text,
            releaseDate: info?.releaseDate.text,
            rating: info?.rating.text,
            cover: info?.cover.text.flatMap { URL(string: $0) },
            episodes: episodes
        )
    }

    func movieDetails(movieID: String) async throws -> MovieDetails {
        let response = try await get(XVodInfoResponse.self, action: "get_vod_info",
                                     extra: [URLQueryItem(name: "vod_id", value: movieID)])
        let info = response.info?.value
        return MovieDetails(
            plot: info?.plot.text,
            genre: info?.genre.text,
            cast: info?.cast.text,
            director: info?.director.text,
            releaseDate: info?.releasedate.text,
            duration: info?.duration.text,
            rating: info?.rating.text,
            poster: info?.movieImage.text.flatMap { URL(string: $0) }
        )
    }

    // MARK: Links de reprodução

    /// Formato padrão Xtream: {servidor}/{tipo}/{usuario}/{senha}/{id}.{extensao}
    func streamURL(type: String, id: String, ext: String) -> URL? {
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
        let user = username.addingPercentEncoding(withAllowedCharacters: allowed) ?? username
        let pass = password.addingPercentEncoding(withAllowedCharacters: allowed) ?? password
        return URL(string: "\(baseURL.absoluteString)/\(type)/\(user)/\(pass)/\(id).\(ext)")
    }
}
