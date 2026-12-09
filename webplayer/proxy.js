// Núcleo do proxy, usado tanto pelo Cloudflare Worker quanto pelo servidor Node local.
//
// GET /                      -> página do player
// GET /p/http/host:porta/... -> busca http://host:porta/... e devolve com CORS liberado
//
// Playlists HLS (.m3u8) são reescritas para que os segmentos também passem pelo proxy.

const UA = 'VLC/3.0.20 LibVLC/3.0.20';
const PASS_HEADERS = ['content-type', 'content-length', 'content-range', 'accept-ranges', 'last-modified', 'etag', 'cache-control'];

export function toProxy(origin, target) {
  const u = new URL(target);
  return origin + '/p/' + u.protocol.slice(0, -1) + '/' + u.host + u.pathname + u.search;
}

function fromProxyPath(pathname, search) {
  // pathname = /p/http/host:porta/caminho
  const m = pathname.match(/^\/p\/(https?)\/([^/]+)(\/.*)?$/);
  if (!m) return null;
  return m[1] + '://' + m[2] + (m[3] || '/') + (search || '');
}

function cors(headers) {
  headers.set('access-control-allow-origin', '*');
  headers.set('access-control-allow-headers', '*');
  headers.set('access-control-allow-methods', 'GET, HEAD, OPTIONS');
  headers.set('access-control-expose-headers', 'content-length, content-range');
  return headers;
}

function rewriteHls(text, base, origin) {
  const abs = ref => {
    try { return toProxy(origin, new URL(ref, base).href); } catch { return ref; }
  };
  return text.split(/\r?\n/).map(line => {
    const t = line.trim();
    if (!t) return line;
    if (t.startsWith('#')) return line.replace(/URI="([^"]+)"/g, (_, ref) => 'URI="' + abs(ref) + '"');
    return abs(t);
  }).join('\n');
}

export async function handle(request, html) {
  const url = new URL(request.url);
  const origin = url.origin;

  if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors(new Headers()) });

  if (url.pathname === '/' || url.pathname === '/index.html') {
    return new Response(html.replace('/*__PROXY__*/', 'window.IPTV_PROXY=true;'), {
      headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-cache' }
    });
  }

  if (!url.pathname.startsWith('/p/')) return new Response('Não encontrado', { status: 404 });
  if (request.method !== 'GET' && request.method !== 'HEAD') return new Response('Método não permitido', { status: 405 });

  const target = fromProxyPath(url.pathname, url.search);
  if (!target) return new Response('Endereço inválido', { status: 400 });

  const headers = new Headers({ 'user-agent': UA, accept: '*/*' });
  const range = request.headers.get('range');
  if (range) headers.set('range', range);

  let upstream;
  try {
    upstream = await fetch(target, { method: request.method, headers, redirect: 'follow' });
  } catch (e) {
    return new Response('Não foi possível acessar o servidor: ' + (e && e.message), { status: 502, headers: cors(new Headers()) });
  }

  const out = new Headers();
  for (const h of PASS_HEADERS) {
    const v = upstream.headers.get(h);
    if (v) out.set(h, v);
  }
  cors(out);

  const finalURL = upstream.url || target;
  const type = (upstream.headers.get('content-type') || '').toLowerCase();
  const looksHls = /\.m3u8(\?|$)/i.test(finalURL) || /\.m3u8(\?|$)/i.test(target) || type.includes('mpegurl');
  const size = +(upstream.headers.get('content-length') || 0);

  if (looksHls && request.method === 'GET' && upstream.ok && size < 5_000_000) {
    const text = await upstream.text();
    if (text.includes('#EXT-X-')) {
      const body = rewriteHls(text, finalURL, origin);
      out.delete('content-length');
      out.set('content-type', 'application/vnd.apple.mpegurl');
      out.set('cache-control', 'no-cache');
      return new Response(body, { status: upstream.status, headers: out });
    }
    out.delete('content-length');
    return new Response(text, { status: upstream.status, headers: out });
  }

  return new Response(upstream.body, { status: upstream.status, headers: out });
}
