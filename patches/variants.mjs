// Per-variant web patches. Lite only changes copy; Plus adds features.

import fs from 'node:fs';
import path from 'node:path';
import { replaceOnce } from './common.mjs';

const SAVED_CAPTION =
	'up to {MAX_SAVED_FLOWS} flows saved in your browser but lost when you clear cookies';

export function applyLite(src) {
	replaceOnce(
		path.join(src, 'src', 'lib', 'components', 'SavedFlows.svelte'),
		SAVED_CAPTION,
		'your {MAX_SAVED_FLOWS} most recent flows, saved on this Mac'
	);
}

export function applyPlus(src, root) {
	const lib = path.join(src, 'src', 'lib');

	replaceOnce(
		path.join(lib, 'components', 'SavedFlows.svelte'),
		SAVED_CAPTION,
		'your {MAX_SAVED_FLOWS} most recent flows; every flow is also kept in File › Show Flow Archive'
	);

	// 1. Flow archive. Each autosave also goes to the shell, which keeps one
	//    JSON file per flow on disk. Upstream drops the oldest flow past 20;
	//    the archive keeps all of them.
	replaceOnce(
		path.join(lib, 'models', 'autoSave.ts'),
		'	// delete old nodes\n',
		`	try {
		const info = $savedNodesDatasMut[flowKey];
		(window as any).webkit?.messageHandlers?.flowerArchive?.postMessage({
			key: flowKey,
			json: data,
			created: info.created,
			names: info.flowInfos.map((f) => f.content),
		});
	} catch {
		// archive is best effort; the in-app save above already happened
	}
	// delete old nodes
`
	);

	// 2. Timer alert. When a running timer reaches zero, tell the shell once,
	//    which plays a chime (if on) and bounces the Dock icon.
	const time = path.join(lib, 'components', 'Time.svelte');
	replaceOnce(time, '	let interval: NodeJS.Timeout | null = null;', '	let interval: NodeJS.Timeout | null = null;\n	let alerted = false;');
	replaceOnce(
		time,
		`			if (time <= 0) {
				time = 0;
			}`,
		`			if (time <= 0) {
				time = 0;
				if (!alerted) {
					alerted = true;
					(window as any).webkit?.messageHandlers?.flowerTimer?.postMessage('done');
				}
			}`
	);
	replaceOnce(time, '	export function start() {\n', '	export function start() {\n		alerted = false;\n');

	// 3. Jump to flow (Cmd+K): search flow names and every box's text.
	fs.copyFileSync(path.join(root, 'plus', 'QuickSwitch.svelte'), path.join(lib, 'components', 'QuickSwitch.svelte'));

	// 4. Hooks the shell calls: open the jump popup, and open a flow file
	//    (File > Open Flow, Finder, or a file dropped on the Dock icon).
	const page = path.join(src, 'src', 'routes', 'app', '+page.svelte');
	replaceOnce(
		page,
		"	import Tab from '$lib/components/Tab.svelte';",
		"	import Tab from '$lib/components/Tab.svelte';\n	import QuickSwitch from '$lib/components/QuickSwitch.svelte';\n	import { popups } from '$lib/models/popup';\n	import { get } from 'svelte/store';"
	);
	replaceOnce(
		page,
		`	onMount(() => {
		window.addEventListener(
			'dragover',`,
		`	onMount(() => {
		(window as any).__flowerQuickSwitch = () => {
			if (get(popups).some((p) => p.component === QuickSwitch)) return;
			openPopup(QuickSwitch, 'Jump to flow');
		};
		(window as any).__flowerOpenJson = (text: string) => {
			try {
				handleUpload(text);
			} catch {
				openPopup(Message, 'File Message', { message: 'Invalid file', error: true });
			}
		};
		window.addEventListener(
			'dragover',`
	);
}
