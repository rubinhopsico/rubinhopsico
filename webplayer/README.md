# IPTV Web Player

A versão para navegador do IPTV Player. Funciona no Safari do iPhone, no Chrome e no computador.

Tem as mesmas funções do app: login com usuário, senha e servidor (Xtream Codes) ou com link M3U, abas Ao vivo, Filmes, Séries, Favoritos e Buscar, temporadas e episódios, e player com HLS.

## Por que precisa de um proxy

Quase todos os servidores IPTV usam `http://` e não autorizam que outros sites leiam os dados deles (CORS). Por isso, uma página aberta direto no navegador não consegue carregar a lista.

A solução é um pequeno servidor intermediário (proxy): a página e os canais passam todos por ele, num endereço `https://` seu. Este projeto já vem com o proxy pronto.

## Opção 1: publicar de graça no Cloudflare (dá para fazer pelo celular)

1. Crie uma conta gratuita em **dash.cloudflare.com**.
2. No menu, abra **Compute (Workers)** › **Workers & Pages** › **Create** › **Create Worker** (pode aparecer como "Start with Hello World!").
3. Dê um nome, por exemplo `meu-iptv`, e clique em **Deploy**.
4. Clique em **Edit code**. Apague todo o código do editor e cole o conteúdo do arquivo [`dist/worker.js`](dist/worker.js).
   - No GitHub, abra o arquivo e use o botão **Copy raw file**.
5. Clique em **Deploy**.
6. Abra o endereço que aparece, algo como `https://meu-iptv.SEU-USUARIO.workers.dev`, e adicione a sua lista.

No iPhone, dá para usar como um app: no Safari, toque em **Compartilhar › Adicionar à Tela de Início**.

> O endereço do seu Worker é público. Qualquer pessoa que souber o link consegue abrir o player, mas não vê as suas listas: elas ficam salvas só no navegador onde você as cadastrou.

## Opção 2: rodar no seu computador

Precisa do Node.js 18 ou mais novo.

```bash
cd webplayer
node server.mjs
```

Abra `http://localhost:8787` no computador. Para abrir no celular, use `http://IP-DO-COMPUTADOR:8787`, com o celular na mesma rede Wi-Fi.

## Limitações

- **Formatos de vídeo:** o Safari do iPhone toca HLS (`.m3u8`) e MP4. Filmes em **MKV/AVI** geralmente não tocam no navegador. Use o link **Abrir no VLC** que aparece no erro.
- **Plano gratuito do Cloudflare:** tem limite de 100 mil requisições por dia. Cada pedaço de vídeo conta como uma requisição, mas o limite é suficiente para uso pessoal. Os termos do Cloudflare não foram feitos para transmitir muito vídeo, então use para uso pessoal e de teste.
- Alguns provedores bloqueiam acessos vindos de servidores na nuvem. Nesse caso, use a opção 2 (computador de casa).

## Arquivos

| Arquivo | Para que serve |
|---|---|
| `index.html` | O player (telas, Xtream, M3U, reprodução) |
| `proxy.js` | O proxy: libera CORS e reescreve playlists HLS |
| `server.mjs` | Servidor local (opção 2) |
| `build.mjs` | Gera `dist/worker.js` juntando o player e o proxy |
| `dist/worker.js` | Arquivo único para colar no Cloudflare (opção 1) |

Depois de alterar `index.html` ou `proxy.js`, rode `node build.mjs` para atualizar o `dist/worker.js`.

O player não vem com nenhum conteúdo nem lista. Use apenas listas e serviços que você tem direito de acessar.
