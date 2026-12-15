// VLD FLOW offline cache. build.mjs fills in the cache name and file list.
// Pages: network first (so a new release shows up), cache when offline.
// Built files: cache first (their names change with every build).
const CACHE = '__CACHE__';
const URLS = __URLS__;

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
