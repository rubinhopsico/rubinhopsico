import SwiftUI

struct CategoryRoute: Hashable {
    let kind: MediaKind
    let category: MediaCategory
}

/// Conteúdo de uma lista: abas Ao vivo, Filmes, Séries, Favoritos e Buscar.
struct LibraryView: View {
    @StateObject private var model: LibraryViewModel
    @StateObject private var favorites: FavoritesStore
    @Environment(\.dismiss) private var dismiss
    @State private var showingAccount = false

    init(playlist: Playlist) {
        _model = StateObject(wrappedValue: LibraryViewModel(playlist: playlist))
        _favorites = StateObject(wrappedValue: FavoritesStore(playlistID: playlist.id))
    }

    var body: some View {
        Group {
            switch model.state {
            case .idle, .loading:
                loadingView
            case .failed(let message):
                errorView(message)
            case .loaded:
                tabs
            }
        }
        .task { await model.loadIfNeeded() }
        .environmentObject(model)
        .environmentObject(favorites)
        .sheet(isPresented: $showingAccount) {
            AccountView(playlist: model.playlist, account: model.account)
        }
    }

    private var tabs: some View {
        TabView {
            ForEach(MediaKind.allCases) { kind in
                NavigationStack {
                    CategoriesView(kind: kind)
                        .toolbar { menu }
                        .browseDestinations()
                }
                .tabItem { Label(kind.title, systemImage: kind.systemImage) }
            }
            NavigationStack {
                FavoritesView()
                    .toolbar { menu }
                    .browseDestinations()
            }
            .tabItem { Label("Favoritos", systemImage: "star") }

            NavigationStack {
                SearchView()
                    .browseDestinations()
            }
            .tabItem { Label("Buscar", systemImage: "magnifyingglass") }
        }
    }

    @ToolbarContentBuilder
    private var menu: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            Button {
                dismiss()
            } label: {
                Label("Listas", systemImage: "chevron.backward")
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button {
                    Task { await model.load(forceRefresh: true) }
                } label: {
                    Label("Atualizar lista", systemImage: "arrow.clockwise")
                }
                Button {
                    showingAccount = true
                } label: {
                    Label("Informações da conta", systemImage: "person.crop.circle")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
    }

    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView().controlSize(.large)
            if case .loading(let message) = model.state {
                Text(message).foregroundStyle(.secondary)
            }
            Text(model.playlist.name).font(.headline)
            Button("Cancelar") { dismiss() }
                .padding(.top, 24)
        }
        .padding()
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 52))
                .foregroundStyle(.orange)
            Text("Não foi possível carregar a lista")
                .font(.title3.bold())
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Tentar de novo") {
                Task { await model.load(forceRefresh: true) }
            }
            .buttonStyle(.borderedProminent)
            Button("Voltar") { dismiss() }
        }
        .padding(32)
    }
}

extension View {
    /// Rotas de navegação comuns a todas as abas.
    func browseDestinations() -> some View {
        navigationDestination(for: CategoryRoute.self) { route in
            ItemsView(kind: route.kind, category: route.category)
        }
        .navigationDestination(for: MediaItem.self) { item in
            switch item.kind {
            case .series: SeriesDetailView(item: item)
            case .movie: MovieDetailView(item: item)
            case .live: ChannelRow(item: item)
            }
        }
    }
}

// MARK: - Categorias

struct CategoriesView: View {
    let kind: MediaKind
    @EnvironmentObject private var model: LibraryViewModel
    @State private var filter = ""

    private var categories: [MediaCategory] {
        let all = model.categories[kind] ?? []
        guard !filter.isBlank else { return all }
        return all.filter { $0.name.range(of: filter, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    var body: some View {
        Group {
            if (model.categories[kind] ?? []).isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: kind.systemImage).font(.largeTitle).foregroundStyle(.secondary)
                    Text("Sua lista não tem \(kind.title.lowercased()).").foregroundStyle(.secondary)
                }
            } else {
                List(categories) { category in
                    NavigationLink(value: CategoryRoute(kind: kind, category: category)) {
                        HStack {
                            Text(category.name)
                                .fontWeight(category.id == MediaCategory.allID ? .semibold : .regular)
                            Spacer()
                            Text("\(category.count)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .listStyle(.plain)
                .searchable(text: $filter, prompt: "Filtrar categorias")
            }
        }
        .navigationTitle(kind.title)
    }
}

// MARK: - Itens de uma categoria

struct ItemsView: View {
    let kind: MediaKind
    let category: MediaCategory
    @EnvironmentObject private var model: LibraryViewModel
    @State private var filter = ""

    private var items: [MediaItem] {
        let all = model.items(kind: kind, categoryID: category.id)
        guard !filter.isBlank else { return all }
        return all.filter { $0.name.range(of: filter, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    var body: some View {
        Group {
            if kind == .live {
                List(items) { item in
                    ChannelRow(item: item)
                }
                .listStyle(.plain)
            } else {
                PosterGrid(items: items)
            }
        }
        .searchable(text: $filter, prompt: "Buscar em \(category.name)")
        .navigationTitle(category.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Favoritos

struct FavoritesView: View {
    @EnvironmentObject private var favorites: FavoritesStore

    var body: some View {
        Group {
            if favorites.items.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "star").font(.largeTitle).foregroundStyle(.secondary)
                    Text("Toque e segure um canal, filme ou série\npara adicionar aos favoritos.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
            } else {
                List {
                    ForEach(MediaKind.allCases) { kind in
                        let items = favorites.items.filter { $0.kind == kind }
                        if !items.isEmpty {
                            Section(kind.title) {
                                ForEach(items) { item in
                                    if kind == .live {
                                        ChannelRow(item: item)
                                    } else {
                                        NavigationLink(value: item) {
                                            ItemRowLabel(item: item)
                                        }
                                        .contextMenu { FavoriteButton(item: item) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Favoritos")
    }
}

// MARK: - Busca

struct SearchView: View {
    @EnvironmentObject private var model: LibraryViewModel
    @State private var query = ""

    var body: some View {
        List {
            if query.trimmingCharacters(in: .whitespaces).count < 2 {
                Text("Digite pelo menos 2 letras para buscar canais, filmes e séries.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(MediaKind.allCases) { kind in
                    let results = model.search(query, kind: kind)
                    if !results.isEmpty {
                        Section("\(kind.title) (\(results.count == 100 ? "100+" : String(results.count)))") {
                            ForEach(results) { item in
                                if kind == .live {
                                    ChannelRow(item: item)
                                } else {
                                    NavigationLink(value: item) {
                                        ItemRowLabel(item: item)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Canais, filmes, séries…")
        .navigationTitle("Buscar")
    }
}

// MARK: - Conta

struct AccountView: View {
    let playlist: Playlist
    let account: AccountInfo?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Lista") {
                    LabeledContent("Nome", value: playlist.name)
                    LabeledContent("Tipo", value: playlist.kind.title)
                    if playlist.kind == .xtream {
                        LabeledContent("Servidor", value: playlist.server)
                        LabeledContent("Usuário", value: playlist.username)
                    }
                }
                if let account {
                    Section("Assinatura") {
                        LabeledContent("Status", value: account.status ?? "—")
                        LabeledContent("Vencimento",
                                       value: account.expiration?.formatted(date: .long, time: .omitted) ?? "Sem vencimento")
                        LabeledContent("Conexões", value: "\(account.activeConnections ?? "0") de \(account.maxConnections ?? "—")")
                        if account.isTrial {
                            LabeledContent("Teste grátis", value: "Sim")
                        }
                    }
                }
            }
            .navigationTitle("Conta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }
}
