import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawn } from 'node:child_process';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');
const distDir = path.join(rootDir, 'dist');
const port = Number(process.env.PORT || 4321);
const watchMode = process.argv.includes('--watch');

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.webmanifest': 'application/manifest+json; charset=utf-8',
  '.xml': 'application/xml; charset=utf-8',
  '.txt': 'text/plain; charset=utf-8',
  '.md': 'text/markdown; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.ico': 'image/x-icon'
};

const server = http.createServer((req, res) => {
  const urlObj = new URL(req.url || '/', `http://localhost:${port}`);
  let pathname = decodeURIComponent(urlObj.pathname);

  // Prevent directory traversal
  const normalized = path.posix.normalize(pathname);
  let targetPath = path.join(distDir, normalized);

  if (!targetPath.startsWith(distDir)) {
    res.writeHead(403, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('403 Forbidden');
    return;
  }

  if (fs.existsSync(targetPath) && fs.statSync(targetPath).isDirectory()) {
    targetPath = path.join(targetPath, 'index.html');
  } else if (!path.extname(targetPath) && fs.existsSync(`${targetPath}.html`)) {
    targetPath = `${targetPath}.html`;
  } else if (!path.extname(targetPath) && fs.existsSync(path.join(targetPath, 'index.html'))) {
    targetPath = path.join(targetPath, 'index.html');
  }

  if (!fs.existsSync(targetPath) || !fs.statSync(targetPath).isFile()) {
    const notFoundHtml = path.join(distDir, '404.html');
    res.writeHead(404, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(fs.existsSync(notFoundHtml) ? fs.readFileSync(notFoundHtml) : '404 Not Found');
    return;
  }

  const ext = path.extname(targetPath).toLowerCase();
  const contentType = MIME_TYPES[ext] || 'application/octet-stream';

  res.writeHead(200, {
    'Content-Type': contentType,
    'Cache-Control': 'no-cache',
    'X-Content-Type-Options': 'nosniff'
  });
  fs.createReadStream(targetPath).pipe(res);
});

server.listen(port, '127.0.0.1', () => {
  console.log(`[SuperRay Web] Static server listening at http://localhost:${port}`);
});

if (watchMode) {
  let debounceTimer = null;
  const srcDir = path.join(rootDir, 'src');
  fs.watch(srcDir, { recursive: true }, () => {
    clearTimeout(debounceTimer);
    debounceTimer = setTimeout(() => {
      console.log('[SuperRay Web] Change detected in src/, rebuilding...');
      spawn(process.execPath, [path.join(__dirname, 'build.mjs')], {
        cwd: rootDir,
        stdio: 'inherit'
      });
    }, 120);
  });
}
