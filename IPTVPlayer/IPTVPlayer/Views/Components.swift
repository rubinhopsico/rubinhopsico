import SwiftUI
import UIKit

/// Imagem da internet com um ícone no lugar enquanto carrega ou se falhar.
struct RemoteImage: View {
    let url: URL?
    var placeholder: String = "photo"
    var contentMode: ContentMode = .fill

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().aspectRatio(contentMode: contentMode)
            } else {
                ZStack {
                    Color(.secondarySystemBackground)
                    Image(systemName: placeholder)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }
}

/// Linha de canal ao vivo: toque para assistir.
struct ChannelRow: View {
    let item: MediaItem

    var body: some View {
        Button {
            if let url = item.streamURL {
                Player.play(PlayableItem(title: item.name, url: url))
            }
        } label: {
            HStack(spacing: 12) {
                RemoteImage(url: item.logo, placeholder: "tv", contentMode: .fit)
                    .frame(width: 56, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                Text(item.name)
                    .lineLimit(2)
                Spacer()
                Image(systemName: "play.circle.fill")
                    .foregroundStyle(.tint)
                    .font(.title3)
            }
        }
        .foregroundStyle(.primary)
        .contextMenu {
            FavoriteButton(item: item)
            if let url = item.streamURL {
                Button {
                    Player.openInVLC(url)
                } label: {
                    Label("Abrir no VLC", systemImage: "arrow.up.forward.app")
                }
                Button {
                    UIPasteboard.general.url = url
                } label: {
                    Label("Copiar link", systemImage: "doc.on.doc")
                }
            }
        }
    }
}

struct ItemRowLabel: View {
    let item: MediaItem

    var body: some View {
        HStack(spacing: 12) {
            RemoteImage(url: item.logo, placeholder: item.kind.systemImage)
                .frame(width: 44, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name).lineLimit(2)
                if let rating = item.rating, rating != "0" {
                    Label(rating, systemImage: "star.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
    }
}

/// Grade de capas para filmes e séries.
struct PosterGrid: View {
    let items: [MediaItem]

    private let columns = [GridItem(.adaptive(minimum: 105, maximum: 160), spacing: 12)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(items) { item in
                    NavigationLink(value: item) {
                        VStack(alignment: .leading, spacing: 6) {
                            RemoteImage(url: item.logo, placeholder: item.kind.systemImage)
                                .aspectRatio(2 / 3, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            Text(item.name)
                                .font(.caption)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .foregroundStyle(.primary)
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu { FavoriteButton(item: item) }
                }
            }
            .padding()
        }
        .overlay {
            if items.isEmpty {
                Text("Nada encontrado").foregroundStyle(.secondary)
            }
        }
    }
}

struct FavoriteButton: View {
    let item: MediaItem
    @EnvironmentObject private var favorites: FavoritesStore

    var body: some View {
        let isFavorite = favorites.contains(item)
        Button {
            favorites.toggle(item)
        } label: {
            Label(isFavorite ? "Remover dos favoritos" : "Adicionar aos favoritos",
                  systemImage: isFavorite ? "star.slash" : "star")
        }
    }
}

/// Bloco "rótulo: valor" usado nas telas de detalhe.
struct InfoLine: View {
    let title: String
    let value: String?

    var body: some View {
        if let value, !value.isEmpty {
            (Text(title + ": ").bold() + Text(value))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
