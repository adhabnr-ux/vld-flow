// Serves a built variant's web folder on localhost for debugging in a browser.
// Usage: node scripts/serve-web.mjs <web dir> <port>
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
const [dir, port] = [path.resolve(process.argv[2]), Number(process.argv[3] || 7899)];
const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png', '.woff2': 'font/woff2', '.woff': 'font/woff', '.json': 'application/json', '.svg': 'image/svg+xml', '.webmanifest': 'application/manifest+json' };
http.createServer((req, res) => {
	const p = decodeURIComponent(new URL(req.url, 'http://x').pathname);
	for (const c of [p, p + '.html', path.posix.join(p, 'index.html')]) {
		const f = path.join(dir, path.normalize(c));
		if (!f.startsWith(dir + path.sep)) continue;
		if (fs.existsSync(f) && fs.statSync(f).isFile()) {
			res.writeHead(200, { 'content-type': types[path.extname(f)] || 'application/octet-stream' });
			return fs.createReadStream(f).pipe(res);
		}
	}
	res.writeHead(404).end('not found');
}).listen(port, '127.0.0.1', () => console.log(`serving ${dir} on http://127.0.0.1:${port}`));
