// VLD FLOW offline cache. build.mjs fills in the cache name and file list.
// Pages: network first (so a new release shows up), cache when offline.
// Built files: cache first (their names change with every build).
const CACHE = 'vld-flow-1.1.8-14b8a851e46e';
const URLS = ["./","./app","./_app/immutable/assets/0.D3obsJFF.css","./_app/immutable/assets/2.BsmFE3uH.css","./_app/immutable/assets/3.Dk-ODqA7.css","./_app/immutable/assets/Icon.B1PHJlzR.css","./_app/immutable/assets/Share.BuXflIbO.css","./_app/immutable/assets/Text.D00dUUvx.css","./_app/immutable/assets/_layout.DW6qyr0x.css","./_app/immutable/assets/_page.BsmFE3uH.css","./_app/immutable/assets/_page.DGgoriLm.css","./_app/immutable/assets/key.B1PHJlzR.css","./_app/immutable/assets/merriweather-sans-latin-300-normal.Bhkn9rQo.woff","./_app/immutable/assets/merriweather-sans-latin-300-normal.DU6Tv2Oa.woff2","./_app/immutable/assets/merriweather-sans-latin-700-normal.B0hN5pI_.woff","./_app/immutable/assets/merriweather-sans-latin-700-normal.D2ahPvNb.woff2","./_app/immutable/assets/merriweather-sans-latin-ext-300-normal.B3YjYEmu.woff","./_app/immutable/assets/merriweather-sans-latin-ext-300-normal.BfLbN2-O.woff2","./_app/immutable/assets/merriweather-sans-latin-ext-700-normal.DGwQlEWD.woff","./_app/immutable/assets/merriweather-sans-latin-ext-700-normal.aV_QeKIH.woff2","./_app/immutable/assets/merriweather-sans-vietnamese-300-normal.B1ReVXA3.woff","./_app/immutable/assets/merriweather-sans-vietnamese-300-normal.Lo9JIVPz.woff2","./_app/immutable/assets/merriweather-sans-vietnamese-700-normal.BBQHBIDv.woff","./_app/immutable/assets/merriweather-sans-vietnamese-700-normal.C90QcUkg.woff2","./_app/immutable/chunks/Share.svelte_svelte_type_style_lang.C8ipqxp4.js","./_app/immutable/chunks/entry.ZDIrfMbe.js","./_app/immutable/chunks/index.BmrJSHVx.js","./_app/immutable/chunks/index.CKNgdoNm.js","./_app/immutable/chunks/key.00fhk04r.js","./_app/immutable/chunks/scheduler.CfAHbr6G.js","./_app/immutable/entry/app.Cnpr782J.js","./_app/immutable/entry/start.CgxmELWY.js","./_app/immutable/nodes/0.aP6n-VsZ.js","./_app/immutable/nodes/1.DFEaKQGL.js","./_app/immutable/nodes/2.COnGXKTs.js","./_app/immutable/nodes/3.lx7LFCer.js","./_app/version.json","./favicon.png","./favicon_old.png","./icon-192.png","./icon-512.png","./manifest.webmanifest","./robots.txt"];

self.addEventListener('install', (event) => {
	event.waitUntil(
		caches
			.open(CACHE)
			.then((cache) => cache.addAll(URLS))
			.then(() => self.skipWaiting())
	);
});

self.addEventListener('activate', (event) => {
	event.waitUntil(
		caches
			.keys()
			.then((keys) => Promise.all(keys.filter((k) => k.startsWith('vld-flow-') && k !== CACHE).map((k) => caches.delete(k))))
			.then(() => self.clients.claim())
	);
});

self.addEventListener('fetch', (event) => {
	const req = event.request;
	if (req.method !== 'GET' || new URL(req.url).origin !== location.origin) return;
	if (req.mode === 'navigate') {
		event.respondWith(
			fetch(req)
				.then((res) => {
					if (res.ok) {
						const copy = res.clone();
						caches.open(CACHE).then((c) => c.put(req, copy));
					}
					return res;
				})
				.catch(() => caches.match(req, { ignoreSearch: true }).then((hit) => hit || caches.match('./app')))
		);
		return;
	}
	event.respondWith(caches.match(req).then((hit) => hit || fetch(req)));
});
