// Tiny static server for the exported web build — no dependencies.
// Usage: node tools/serve_web.mjs [port]
// Then open http://localhost:8080
import { createServer } from "node:http";
import { readFile, stat } from "node:fs/promises";
import { join, extname, normalize } from "node:path";

const root = join(import.meta.dirname, "..", "build", "web");
const port = Number(process.argv[2] || 8080);

const MIME = {
	".html": "text/html; charset=utf-8",
	".js": "text/javascript; charset=utf-8",
	".mjs": "text/javascript; charset=utf-8",
	".wasm": "application/wasm",
	".pck": "application/octet-stream",
	".png": "image/png",
	".svg": "image/svg+xml",
	".json": "application/json",
	".ico": "image/x-icon",
	".data": "application/octet-stream",
};

createServer(async (req, res) => {
	try {
		let path = decodeURIComponent(new URL(req.url, "http://x").pathname);
		if (path.endsWith("/")) path += "index.html";
		const file = normalize(join(root, path));
		if (!file.startsWith(root)) {
			res.writeHead(403).end("Forbidden");
			return;
		}
		const s = await stat(file);
		if (s.isDirectory()) throw new Error("dir");
		const body = await readFile(file);
		res.writeHead(200, {
			"Content-Type": MIME[extname(file)] || "application/octet-stream",
			"Content-Length": body.length,
			// gzip precompression would go here in real hosting; keep it simple
		});
		res.end(body);
	} catch {
		res.writeHead(404, { "Content-Type": "text/plain" }).end("Not found");
	}
}).listen(port, () => {
	console.log(`River Raid 3D (web) -> http://localhost:${port}`);
	console.log(`Serving ${root}`);
});