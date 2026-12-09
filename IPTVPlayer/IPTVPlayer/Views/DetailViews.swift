import SwiftUI

// MARK: - Filme

struct MovieDetailView: View {
    let item: MediaItem
    @EnvironmentObject private var model: LibraryViewModel
    @EnvironmentObject private var favorites: FavoritesStore
    @State private var details: MovieDetails?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 16) {
                    RemoteImage(url: details?.poster ?? item.logo, placeholder: "film")
                        .frame(width: 130, height: 195)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.name).font(.title3.bold())
                        InfoLine(title: "Ano", value: details?.releaseDate)
                        InfoLine(title: "Duração", value: details?.duration)
                        InfoLine(title: "Gênero", value: details?.genre)
                        InfoLine(title: "Nota", value: details?.rating ?? item.rating)
                    }
                }

                Button {
                    if let url = item.streamURL {
                        Player.play(PlayableItem(title: item.name, url: url))
                    }
                } label: {
                    Label("Assistir", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(item.streamURL == nil)

                HStack {
                    Button {
                        favorites.toggle(item)
                    } label: {
                        Label("Favorito", systemImage: favorites.contains(item) ? "star.fill" : "star")
                            .frame(maxWidth: .infinity)
                    }
                    Button {
                        if let url = item.streamURL { Player.openInVLC(url) }
                    } label: {
                        Label("Abrir no VLC", systemImage: "arrow.up.forward.app")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.bordered)

                if let ext = item.containerExtension, ["mkv", "avi", "wmv", "flv"].contains(ext.lowercased()) {
                    Label("Este filme está em .\(ext). Se não abrir no player do app, use \"Abrir no VLC\".",
                          systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let plot = details?.plot ?? item.plot {
                    Text(plot)
                }
                InfoLine(title: "Diretor", value: details?.director)
                InfoLine(title: "Elenco", value: details?.cast)
            }
            .padding()
        }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { details = await model.movieDetails(for: item) }
    }
}

// MARK: - Série

struct SeriesDetailView: View {
    let item: MediaItem
    @EnvironmentObject private var model: LibraryViewModel
    @EnvironmentObject private var favorites: FavoritesStore
    @State private var details: SeriesDetails?
    @State private var errorMessage: String?
    @State private var season = 1

    private var episodes: [Episode] {
        details?.episodes.filter { $0.season == season } ?? []
    }

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: 16) {
                    RemoteImage(url: details?.cover ?? item.logo, placeholder: "play.rectangle.on.rectangle")
                        .frame(width: 110, height: 165)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.name).font(.title3.bold())
                        InfoLine(title: "Lançamento", value: details?.releaseDate)
                        InfoLine(title: "Gênero", value: details?.genre)
                        InfoLine(title: "Nota", value: details?.rating ?? item.rating)
                        Button {
                            favorites.toggle(item)
                        } label: {
                            Label("Favorito", systemImage: favorites.contains(item) ? "star.fill" : "star")
                        }
                        .buttonStyle(.bordered)
                    }
                }
                if let plot = details?.plot {
                    Text(plot).font(.subheadline)
                }
            }
            .listRowSeparator(.hidden)

            if let details {
                if details.seasons.count > 1 {
                    Section {
                        Picker("Temporada", selection: $season) {
                            ForEach(details.seasons, id: \.self) { number in
                                Text("Temporada \(number)").tag(number)
                            }
                        }
                    }
                }
                Section(details.seasons.count > 1 ? "Episódios" : "Episódios (\(episodes.count))") {
                    if episodes.isEmpty {
                        Text("Nenhum episódio disponível.").foregroundStyle(.secondary)
                    }
                    ForEach(episodes) { episode in
                        EpisodeRow(episode: episode, seriesName: item.name)
                    }
                }
            } else if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                    Button("Tentar de novo") { Task { await load() } }
                }
            } else {
                Section {
                    HStack {
                        Spacer()
                        ProgressView("Carregando episódios…")
                        Spacer()
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        errorMessage = nil
        do {
            let loaded = try await model.seriesDetails(for: item)
            details = loaded
            if !loaded.seasons.contains(season), let first = loaded.seasons.first {
                season = first
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct EpisodeRow: View {
    let episode: Episode
    let seriesName: String

    var body: some View {
        Button {
            if let url = episode.url {
                Player.play(PlayableItem(title: "\(seriesName) - \(episode.title)", url: url))
            }
        } label: {
            HStack(spacing: 12) {
                RemoteImage(url: episode.image, placeholder: "play.rectangle")
                    .frame(width: 96, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 3) {
                    Text(episode.number > 0 ? "\(episode.number). \(episode.title)" : episode.title)
                        .lineLimit(2)
                    if let duration = episode.duration {
                        Text(duration).font(.caption).foregroundStyle(.secondary)
                    }
                    if let plot = episode.plot {
                        Text(plot).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer()
                Image(systemName: "play.circle.fill").foregroundStyle(.tint)
            }
        }
        .foregroundStyle(.primary)
        .contextMenu {
            if let url = episode.url {
                Button {
                    Player.openInVLC(url)
                } label: {
                    Label("Abrir no VLC", systemImage: "arrow.up.forward.app")
                }
            }
        }
    }
}
