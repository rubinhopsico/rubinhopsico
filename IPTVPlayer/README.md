# IPTV Player (iOS)

Um app para iPhone e iPad que toca a **sua** lista IPTV: canais ao vivo, filmes e séries.

## O que o app faz

- **Duas formas de adicionar a lista:**
  - **Usuário e senha** (Xtream Codes): você informa o servidor (ex.: `http://servidor.com:8080`), o usuário e a senha.
  - **Link M3U**: você cola o link da lista (ex.: `http://servidor.com/get.php?username=...&password=...&type=m3u_plus`).
  - Se o link M3U tiver `username` e `password`, o app oferece **converter** para usuário e senha. Assim os filmes e séries aparecem com capa, sinopse e episódios.
- **Abas:** Ao vivo, Filmes, Séries, Favoritos e Buscar.
- **Categorias** iguais às da sua lista, com a quantidade de itens e um filtro em cada uma.
- **Filmes:** capa, sinopse, ano, gênero, elenco e nota (quando o servidor fornece).
- **Séries:** temporadas e episódios. Numa lista M3U, os episódios do tipo `Nome S01E02` são agrupados por série.
- **Player nativo do iPhone:** tela cheia, AirPlay para a TV, Picture in Picture e som em segundo plano.
- **Abrir no VLC:** para formatos que o player do iPhone não toca (MKV, AVI).
- **Favoritos:** toque e segure um canal, filme ou série.
- **Várias listas** salvas. Usuário e senha ficam guardados no **Keychain** (cofre do iPhone).
- **Informações da conta:** vencimento e número de conexões (no modo usuário e senha).

## Como instalar no iPhone

### Opção A: você tem um Mac

1. Instale o Xcode (App Store) e o XcodeGen: `brew install xcodegen`
2. Nesta pasta, rode `xcodegen generate`.
3. Abra `IPTVPlayer.xcodeproj`.
4. Em *Signing & Capabilities*, escolha o seu Apple ID em **Team**. Se o identificador `com.rubinho.iptvplayer` der conflito, troque por outro.
5. Conecte o iPhone e aperte ▶︎ (Run). No iPhone, vá em *Ajustes › Geral › VPN e Gerenciamento de Dispositivos* e confie no seu perfil de desenvolvedor.

> Com um Apple ID gratuito, o app instalado funciona por 7 dias. Depois disso é só instalar de novo. Com a conta paga de desenvolvedor (US$ 99/ano), ele vale por 1 ano.

### Opção B: você não tem um Mac

A cada alteração nesta pasta, o GitHub compila o app automaticamente (aba **Actions** do repositório, workflow *Build do app iOS*). No fim da execução fica disponível o arquivo **IPTVPlayer-unsigned-ipa**.

1. Baixe o arquivo em *Actions › (última execução) › Artifacts* e descompacte. Dentro dele está o `IPTVPlayer-unsigned.ipa`.
2. Instale com o **Sideloadly** ou o **AltStore** (Windows ou Mac), entrando com o seu Apple ID. Eles assinam o app e o instalam no iPhone.

## Limitações conhecidas

- O player nativo do iOS toca HLS (`.m3u8`), MP4 e MOV. Canais ao vivo do Xtream já são abertos em `.m3u8`. Filmes em **MKV/AVI** podem não abrir: use o botão **Abrir no VLC**.
- Listas M3U muito grandes (centenas de milhares de itens) demoram alguns segundos para carregar na primeira vez. Depois, o app usa uma cópia salva no aparelho. Use *⋯ › Atualizar lista* para baixar de novo.
- Guia de programação (EPG) ainda não está incluído.

## Estrutura do código

```
IPTVPlayer/
├── project.yml                 # definição do projeto (XcodeGen)
└── IPTVPlayer/
    ├── App/                    # ponto de entrada
    ├── Models/                 # Playlist, MediaItem, Episode…
    ├── Services/               # API Xtream, leitor M3U, Keychain, favoritos
    ├── ViewModels/             # carregamento e organização da lista
    └── Views/                  # telas SwiftUI e player
```

O app é só um player. Ele não vem com nenhum conteúdo nem lista. Use apenas listas e serviços que você tem direito de acessar.
