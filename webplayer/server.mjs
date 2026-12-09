// Servidor local: roda o player e o proxy no seu computador.
// Uso: node server.mjs   (depois abra http://localhost:8787 ou http://IP-do-computador:8787 no celular)
import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';
import { Readable } from 'node:stream';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { handle } from './proxy.js';

const dir = dirname(fileURLToPath(import.meta.url));
const port = +(process.env.PORT || 8787);

createServer(async (req, res) => {
  try {
    const html = readFileSync(join(dir, 'index.html'), 'utf8');
    const host = req.headers.host || 'localhost:' + port;
    const headers = req.headers.range ? { range: req.headers.range } : {};
    const request = new Request('http://' + host + req.url, { method: req.method, headers });
    const response = await handle(request, html);
    res.writeHead(response.status, Object.fromEntries(response.headers));
    if (response.body && req.method !== 'HEAD') {
      const stream = Readable.fromWeb(response.body);
      stream.on('error', () => res.destroy());
      req.on('close', () => stream.destroy());
      stream.pipe(res);
    } else {
      res.end();
    }
  } catch (e) {
    res.writeHead(500);
    res.end(String(e && e.message));
  }
}).listen(port, () => console.log('IPTV Web Player em http://localhost:' + port));
