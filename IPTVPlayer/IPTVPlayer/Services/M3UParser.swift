import Foundation

/// Resultado da leitura de uma lista M3U.
struct M3UResult {
    var items: [MediaKind: [MediaItem]] = [:]
    var categories: [MediaKind: [MediaCategory]] = [:]
    /// Episódios agrupados por série (chave = id do MediaItem da série).
    var seriesEpisodes: [String: [Episode]] = [:]
}

/// Lê listas no formato #EXTM3U / #EXTINF, como as geradas por get.php?type=m3u_plus.
enum M3UParser {

    private struct Entry {
        var name: String
        var logo: URL?
        var group: String
        var url: URL
    }

    static func parse(_ text: String) -> M3UResult {
        let entries = readEntries(text)
        var result = M3UResult()

        var groupIDs: [MediaKind: [String: String]] = [:]
        var groupOrder: [MediaKind: [String]] = [:]
        var counts: [MediaKind: [String: Int]] = [:]

        func categoryID(kind: MediaKind, group: String) -> String {
            if let id = groupIDs[kind]?[group] { return id }
            let id = "\(kind.rawValue)-\(groupIDs[kind]?.count ?? 0)"
            groupIDs[kind, default: [:]][group] = id
            groupOrder[kind, default: []].append(group)
            return id
        }

        var seriesItems: [String: MediaItem] = [:]
        var seriesOrder: [String] = []

        for (index, entry) in entries.enumerated() {
            let kind = classify(entry)
            let catID = categoryID(kind: kind, group: entry.group)

            if kind == .series, let parsed = parseEpisodeName(entry.name) {
                // Agrupa "Nome S01E02" numa única série com temporadas e episódios.
                let seriesID = "series-\(catID)-\(parsed.title.lowercased())"
                if seriesItems[seriesID] == nil {
                    seriesItems[seriesID] = MediaItem(
                        id: seriesID, remoteID: seriesID, name: parsed.title, logo: entry.logo,
                        categoryID: catID, kind: .series, streamURL: nil,
                        containerExtension: nil, rating: nil, plot: nil
                    )
                    seriesOrder.append(seriesID)
                    counts[.series, default: [:]][catID, default: 0] += 1
                }
                result.seriesEpisodes[seriesID, default: []].append(Episode(
                    id: "ep-\(index)", season: parsed.season, number: parsed.episode,
                    title: entry.name, url: entry.url, image: entry.logo, plot: nil, duration: nil
                ))
                continue
            }

            let item = MediaItem(
                id: "\(kind.rawValue)-\(index)", remoteID: String(index), name: entry.name, logo: entry.logo,
                categoryID: catID, kind: kind, streamURL: entry.url,
                containerExtension: entry.url.pathExtension.lowercased(), rating: nil, plot: nil
            )
            if kind == .series {
                // Episódio solto sem padrão SxxEyy: vira uma "série" de um episódio só.
                seriesItems[item.id] = item
                seriesOrder.append(item.id)
                counts[.series, default: [:]][catID, default: 0] += 1
                result.seriesEpisodes[item.id] = [Episode(
                    id: "ep-\(index)", season: 1, number: 1, title: entry.name,
                    url: entry.url, image: entry.logo, plot: nil, duration: nil
                )]
            } else {
                result.items[kind, default: []].append(item)
                counts[kind, default: [:]][catID, default: 0] += 1
            }
        }

        result.items[.series] = seriesOrder.compactMap { seriesItems[$0] }
        for key in result.seriesEpisodes.keys {
            result.seriesEpisodes[key]?.sort { ($0.season, $0.number) < ($1.season, $1.number) }
        }

        for kind in MediaKind.allCases {
            result.categories[kind] = (groupOrder[kind] ?? []).compactMap { group in
                guard let id = groupIDs[kind]?[group] else { return nil }
                let count = counts[kind]?[id] ?? 0
                guard count > 0 else { return nil }
                return MediaCategory(id: id, name: group, count: count)
            }
        }
        return result
    }

    // MARK: - Leitura das linhas

    private static func readEntries(_ text: String) -> [Entry] {
        var entries: [Entry] = []
        var pendingName: String?
        var pendingLogo: URL?
        var pendingGroup: String?

        text.enumerateLines { rawLine, _ in
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { return }

            if line.hasPrefix("#EXTINF") {
                let (attributes, name) = parseExtInf(line)
                pendingName = name.isEmpty ? (attributes["tvg-name"] ?? "Sem nome") : name
                pendingLogo = attributes["tvg-logo"].flatMap { $0.isEmpty ? nil : URL(string: $0) }
                pendingGroup = attributes["group-title"]
            } else if line.hasPrefix("#EXTGRP:") {
                if pendingGroup == nil || pendingGroup?.isEmpty == true {
                    pendingGroup = String(line.dropFirst("#EXTGRP:".count))
                }
            } else if line.hasPrefix("#") {
                return
            } else if let name = pendingName, let url = URL(string: line) ?? URL(string: line.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "") {
                let group = (pendingGroup?.isEmpty == false ? pendingGroup! : "Sem categoria")
                entries.append(Entry(name: name, logo: pendingLogo, group: group, url: url))
                pendingName = nil
                pendingLogo = nil
                pendingGroup = nil
            }
        }
        return entries
    }

    /// `#EXTINF:-1 tvg-id="x" tvg-logo="y" group-title="z",Nome do canal`
    private static func parseExtInf(_ line: String) -> ([String: String], String) {
        var attributes: [String: String] = [:]
        let chars = Array(line)
        var i = 0
        var nameStart: Int?

        // Pula "#EXTINF:" e a duração.
        while i < chars.count, chars[i] != " ", chars[i] != "," { i += 1 }

        while i < chars.count {
            let c = chars[i]
            if c == "," {
                nameStart = i + 1
                break
            }
            if c == " " || c == "\t" {
                i += 1
                continue
            }
            // Lê chave=valor
            var key = ""
            while i < chars.count, chars[i] != "=", chars[i] != " ", chars[i] != "," {
                key.append(chars[i])
                i += 1
            }
            if i < chars.count, chars[i] == "=" {
                i += 1
                var value = ""
                if i < chars.count, chars[i] == "\"" {
                    i += 1
                    while i < chars.count, chars[i] != "\"" {
                        value.append(chars[i])
                        i += 1
                    }
                    i += 1 // fecha aspas
                } else {
                    while i < chars.count, chars[i] != " ", chars[i] != "," {
                        value.append(chars[i])
                        i += 1
                    }
                }
                attributes[key.lowercased()] = value
            }
        }

        let name = nameStart.map { String(chars[$0...]).trimmingCharacters(in: .whitespaces) } ?? ""
        return (attributes, name)
    }

    // MARK: - Classificação

    private static func classify(_ entry: Entry) -> MediaKind {
        let url = entry.url.absoluteString.lowercased()
        if url.contains("/series/") { return .series }
        if url.contains("/movie/") { return .movie }
        if url.contains("/live/") { return .live }

        let group = entry.group.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        if group.contains("serie") || group.contains("series") || group.contains("novela") || group.contains("anime") {
            return .series
        }
        if group.contains("filme") || group.contains("movie") || group.contains("vod") || group.contains("cinema") {
            return .movie
        }
        let ext = entry.url.pathExtension.lowercased()
        if ["mp4", "mkv", "avi", "mov", "m4v"].contains(ext) {
            return parseEpisodeName(entry.name) != nil ? .series : .movie
        }
        return .live
    }

    private static let episodeRegex = try! NSRegularExpression(
        pattern: #"^(.*?)[\s._\-]*S(\d{1,2})\s*[\._-]?\s*E(\d{1,4})"#,
        options: [.caseInsensitive]
    )

    /// "Breaking Bad S02E05" → ("Breaking Bad", 2, 5)
    static func parseEpisodeName(_ name: String) -> (title: String, season: Int, episode: Int)? {
        let range = NSRange(name.startIndex..., in: name)
        guard let match = episodeRegex.firstMatch(in: name, range: range),
              let titleRange = Range(match.range(at: 1), in: name),
              let seasonRange = Range(match.range(at: 2), in: name),
              let episodeRange = Range(match.range(at: 3), in: name),
              let season = Int(name[seasonRange]),
              let episode = Int(name[episodeRange]) else {
            return nil
        }
        let title = name[titleRange].trimmingCharacters(in: CharacterSet(charactersIn: " -_.|"))
        guard !title.isEmpty else { return nil }
        return (title, season, episode)
    }
}
