// Desktop build of Flower: same as upstream, plus one alias that swaps
// Vercel Analytics for a no-op so the desktop app sends no telemetry.
import { sveltekit } from '@sveltejs/kit/vite';
import { defineConfig } from 'vite';
import { fileURLToPath } from 'node:url';

export default defineConfig({
	plugins: [sveltekit()],
	resolve: {
		alias: {
			'@vercel/analytics': fileURLToPath(
				new URL('./desktop-overrides/vercel-analytics-stub.js', import.meta.url)
			)
		}
	}
});
