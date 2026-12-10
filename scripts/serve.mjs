// 极简静态服务器，用于本地预览管理页与接口文档（含 MD Raw / 下载）
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { dirname, extname, join, normalize, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const projectRoot = resolve(__dirname, '..');
const root = resolve(process.argv[2] ?? join(projectRoot, 'ui'));
const port = Number(process.argv[3] ?? 4173);
const apiMdPath = join(projectRoot, 'docs', 'API.md');

const types = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.md': 'text/markdown; charset=utf-8',
  '.yaml': 'text/yaml; charset=utf-8',
  '.svg': 'image/svg+xml',
};

createServer(async (req, res) => {
  const url = new URL(req.url, 'http://localhost');
  let p = decodeURIComponent(url.pathname);

  // 接口文档 MD Raw 与下载：单一数据源指向 docs/API.md
  if (p === '/API.md' || p === '/api.md' || p === '/docs/API.md') {
    try {
      const data = await readFile(apiMdPath);
      const headers = {
        'Content-Type': 'text/markdown; charset=utf-8',
        'Cache-Control': 'no-store',
      };
      if (url.searchParams.get('download') === '1') {
        headers['Content-Disposition'] = 'attachment; filename="API.md"';
      }
      res.writeHead(200, headers);
      res.end(data);
    } catch {
      res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end('API.md not found');
    }
    return;
  }

  // 人类阅读版接口文档页面
  if (p === '/docs' || p === '/docs/') p = '/docs.html';
  // 目录形式访问时补 index.html
  if (p.endsWith('/')) p += 'index.html';

  const file = join(root, normalize(p).replace(/^([/\\])+/, ''));
  try {
    const data = await readFile(file);
    res.writeHead(200, {
      'Content-Type': types[extname(file)] ?? 'application/octet-stream',
      'Cache-Control': 'no-store',
    });
    res.end(data);
  } catch {
    res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('not found');
  }
}).listen(port, '127.0.0.1', () => {
  console.log(`serving ${root} at http://127.0.0.1:${port}`);
});
