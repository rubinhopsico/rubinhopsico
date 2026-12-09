import Foundation

// Os servidores Xtream Codes devolvem JSON pouco padronizado: o mesmo campo pode vir
// como número, texto, null ou até como lista vazia. Estes tipos aceitam todas as variações.

/// Lê qualquer valor simples como texto.
struct LossyString: Decodable, Hashable {
    let value: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            value = nil
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let int = try? container.decode(Int.self) {
            value = String(int)
        } else if let double = try? container.decode(Double.self) {
            value = String(double)
        } else if let bool = try? container.decode(Bool.self) {
            value = bool ? "1" : "0"
        } else {
            value = nil
        }
    }
}

/// Tenta decodificar `T`; se o formato for inesperado, fica `nil` em vez de falhar tudo.
struct Lossy<T: Decodable>: Decodable {
    let value: T?

    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

extension Optional where Wrapped == LossyString {
    var text: String? {
        guard let value = self?.value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        return value
    }
}

struct XAuthResponse: Decodable {
    let userInfo: XUserInfo?
}

struct XUserInfo: Decodable {
    let auth: LossyString?
    let status: LossyString?
    let expDate: LossyString?
    let isTrial: LossyString?
    let activeCons: LossyString?
    let maxConnections: LossyString?
}

struct XCategory: Decodable {
    let categoryId: LossyString?
    let categoryName: LossyString?
}

struct XStream: Decodable {
    let streamId: LossyString?
    let name: LossyString?
    let streamIcon: LossyString?
    let categoryId: LossyString?
    let containerExtension: LossyString?
    let rating: LossyString?
}

struct XSeries: Decodable {
    let seriesId: LossyString?
    let name: LossyString?
    let cover: LossyString?
    let categoryId: LossyString?
    let rating: LossyString?
    let plot: LossyString?
}

struct XSeriesInfoResponse: Decodable {
    let info: XSeriesDetails?
    let episodes: [XEpisode]

    private enum CodingKeys: String, CodingKey {
        case info, episodes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let lossyInfo = try? container.decodeIfPresent(Lossy<XSeriesDetails>.self, forKey: .info)
        info = lossyInfo?.value

        // "episodes" normalmente é {"1": [...], "2": [...]}, mas alguns servidores mandam [[...], [...]].
        if let bySeason = try? container.decode([String: [Lossy<XEpisode>]].self, forKey: .episodes) {
            episodes = bySeason.flatMap { key, list in
                list.compactMap(\.value).map { $0.withSeasonFallback(Int(key)) }
            }
        } else if let lists = try? container.decode([[Lossy<XEpisode>]].self, forKey: .episodes) {
            episodes = lists.enumerated().flatMap { index, list in
                list.compactMap(\.value).map { $0.withSeasonFallback(index + 1) }
            }
        } else {
            episodes = []
        }
    }
}

struct XSeriesDetails: Decodable {
    let name: LossyString?
    let cover: LossyString?
    let plot: LossyString?
    let cast: LossyString?
    let genre: LossyString?
    let releaseDate: LossyString?
    let rating: LossyString?
}

struct XEpisode: Decodable {
    let id: LossyString?
    let episodeNum: LossyString?
    let title: LossyString?
    let containerExtension: LossyString?
    let season: LossyString?
    let info: Lossy<XEpisodeInfo>?
    var seasonFallback: Int? = nil

    private enum CodingKeys: String, CodingKey {
        case id, episodeNum, title, containerExtension, season, info
    }

    func withSeasonFallback(_ value: Int?) -> XEpisode {
        var copy = self
        copy.seasonFallback = value
        return copy
    }
}

struct XEpisodeInfo: Decodable {
    let movieImage: LossyString?
    let plot: LossyString?
    let duration: LossyString?
}

struct XVodInfoResponse: Decodable {
    let info: Lossy<XVodInfo>?
}

struct XVodInfo: Decodable {
    let movieImage: LossyString?
    let plot: LossyString?
    let genre: LossyString?
    let cast: LossyString?
    let director: LossyString?
    let releasedate: LossyString?
    let duration: LossyString?
    let rating: LossyString?
}
