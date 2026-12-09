// Desktop build of Flower: replaces upstream's Vercel adapter.
// Every route already sets `prerender = true` and `ssr = false`, so the whole
// app is static files. This tiny adapter does what @sveltejs/adapter-static
// does for that case, inlined so the build needs no extra npm package.
import { vitePreprocess } from '@sveltejs/vite-plugin-svelte';

const OUT = 'build';

/** @type {import('@sveltejs/kit').Adapter} */
const desktopStaticAdapter = {
	name: 'flower-desktop-static',
	async adapt(builder) {
		builder.rimraf(OUT);
		builder.writeClient(OUT);
		builder.writePrerendered(OUT);
	}
};

/** @type {import('@sveltejs/kit').Config} */
export default {
	preprocess: vitePreprocess(),
	kit: { adapter: desktopStaticAdapter }
};
