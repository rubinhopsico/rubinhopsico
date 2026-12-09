import SwiftUI

/// Tela inicial: listas IPTV salvas.
struct PlaylistsView: View {
    @EnvironmentObject private var store: PlaylistStore
    @State private var editing: Playlist?
    @State private var showingNew = false
    @State private var opened: Playlist?

    var body: some View {
        NavigationStack {
            Group {
                if store.playlists.isEmpty {
                    emptyState
                } else {
                    List {
                        ForEach(store.playlists) { playlist in
                            Button {
                                opened = playlist
                            } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: playlist.kind == .xtream ? "server.rack" : "list.bullet.rectangle")
                                        .font(.title2)
                                        .foregroundStyle(.tint)
                                        .frame(width: 36)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(playlist.name).font(.headline)
                                        Text(playlist.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                            .foregroundStyle(.primary)
                            .swipeActions(edge: .leading) {
                                Button("Editar") { editing = playlist }.tint(.orange)
                            }
                        }
                        .onDelete(perform: store.delete)
                    }
                }
            }
            .navigationTitle("Minhas listas")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingNew = true
                    } label: {
                        Label("Adicionar", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingNew) {
                PlaylistFormView(playlist: nil) { opened = $0 }
            }
            .sheet(item: $editing) { playlist in
                PlaylistFormView(playlist: playlist, onSaved: nil)
            }
            .fullScreenCover(item: $opened) { playlist in
                LibraryView(playlist: playlist)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "tv.and.mediabox")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
            Text("Nenhuma lista ainda")
                .font(.title2.bold())
            Text("Adicione sua lista IPTV com usuário, senha e servidor, ou com o link M3U.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button {
                showingNew = true
            } label: {
                Label("Adicionar lista", systemImage: "plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(32)
    }
}

/// Formulário para criar ou editar uma lista.
struct PlaylistFormView: View {
    @EnvironmentObject private var store: PlaylistStore
    @Environment(\.dismiss) private var dismiss

    @State private var draft: Playlist
    @State private var checking = false
    @State private var errorMessage: String?
    private let isNew: Bool
    private let onSaved: ((Playlist) -> Void)?

    init(playlist: Playlist?, onSaved: ((Playlist) -> Void)?) {
        _draft = State(initialValue: playlist ?? Playlist(name: "", kind: .xtream))
        isNew = playlist == nil
        self.onSaved = onSaved
    }

    private var canSave: Bool {
        switch draft.kind {
        case .xtream:
            return !draft.server.isBlank && !draft.username.isBlank && !draft.password.isBlank
        case .m3u:
            return !draft.m3uURL.isBlank
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Tipo", selection: $draft.kind) {
                        ForEach(PlaylistKind.allCases) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                }

                Section("Nome") {
                    TextField("Ex.: Minha TV", text: $draft.name)
                }

                if draft.kind == .xtream {
                    Section {
                        TextField("http://servidor.com:8080", text: $draft.server)
                            .keyboardType(.URL)
                            .textContentType(.URL)
                        TextField("Usuário", text: $draft.username)
                            .textContentType(.username)
                        SecureField("Senha", text: $draft.password)
                            .textContentType(.password)
                    } header: {
                        Text("Dados de acesso (Xtream Codes)")
                    } footer: {
                        Text("São os dados que o seu provedor enviou: servidor (com a porta), usuário e senha.")
                    }
                } else {
                    Section {
                        TextField("http://servidor.com/get.php?username=…", text: $draft.m3uURL, axis: .vertical)
                            .keyboardType(.URL)
                            .lineLimit(2...5)
                    } header: {
                        Text("Link da lista M3U")
                    } footer: {
                        Text("Dica: se o link tiver username= e password=, o app pode usar usuário e senha para carregar filmes e séries com capas e episódios. Toque em \"Converter\" abaixo.")
                    }
                    if Playlist.xtreamCredentials(fromM3U: draft.m3uURL) != nil {
                        Section {
                            Button("Converter para usuário e senha") {
                                if let converted = Playlist.xtreamCredentials(fromM3U: draft.m3uURL) {
                                    draft.server = converted.server
                                    draft.username = converted.username
                                    draft.password = converted.password
                                    draft.kind = .xtream
                                }
                            }
                        }
                    }
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .disabled(checking)
            .navigationTitle(isNew ? "Nova lista" : "Editar lista")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if checking {
                        ProgressView()
                    } else {
                        Button("Salvar") { Task { await save() } }
                            .disabled(!canSave)
                    }
                }
            }
        }
    }

    private func save() async {
        errorMessage = nil
        if draft.name.isBlank {
            draft.name = draft.kind == .xtream ? (XtreamClient.normalize(server: draft.server)?.host ?? "Minha lista") : "Lista M3U"
        }
        if draft.kind == .xtream {
            checking = true
            defer { checking = false }
            do {
                _ = try await XtreamClient(playlist: draft).authenticate()
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        } else {
            guard let url = URL(string: draft.m3uURL.trimmingCharacters(in: .whitespacesAndNewlines)), url.scheme != nil else {
                errorMessage = IPTVError.invalidURL.localizedDescription
                return
            }
            M3UCache.remove(for: draft.id) // força baixar a versão nova
        }
        let saved = draft
        store.upsert(saved)
        dismiss()
        if let onSaved {
            // Espera o formulário fechar antes de abrir a lista.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { onSaved(saved) }
        }
    }
}

extension String {
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

extension Playlist {
    /// Extrai servidor, usuário e senha de um link do tipo http://host:porta/get.php?username=X&password=Y
    static func xtreamCredentials(fromM3U link: String) -> (server: String, username: String, password: String)? {
        guard let components = URLComponents(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = components.host,
              let user = components.queryItems?.first(where: { $0.name == "username" })?.value, !user.isEmpty,
              let pass = components.queryItems?.first(where: { $0.name == "password" })?.value, !pass.isEmpty else {
            return nil
        }
        let scheme = components.scheme ?? "http"
        let port = components.port.map { ":\($0)" } ?? ""
        return ("\(scheme)://\(host)\(port)", user, pass)
    }
}
