// Gera dist/worker.js: um único arquivo para colar no editor do Cloudflare Workers.
// Uso: node build.mjs
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const dir = dirname(fileURLToPath(import.meta.url));
const html = readFileSync(join(dir, 'index.html'), 'utf8');
const proxy = readFileSync(join(dir, 'proxy.js'), 'utf8').replace(/^export /gm, '');

const worker = `// IPTV Web Player: player + proxy em um único Cloudflare Worker.
// Gerado por build.mjs a partir de index.html e proxy.js. Não edite à mão.

const HTML = ${JSON.stringify(html)};

${proxy}
export default {
  fetch(request) {
    return handle(request, HTML);
  }
};
`;

mkdirSync(join(dir, 'dist'), { recursive: true });
writeFileSync(join(dir, 'dist', 'worker.js'), worker);
console.log('dist/worker.js gerado (' + Math.round(worker.length / 1024) + ' KB)');
