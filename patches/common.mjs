// Patches every variant needs to run upstream Flower inside the native shell.
// The first four match debate-flow-desktop's build; the fifth is new here.

import fs from 'node:fs';
import path from 'node:path';

export function replaceOnce(file, find, replacement) {
	const before = fs.readFileSync(file, 'utf8');
	const count = before.split(find).length - 1;
	if (count !== 1) {
		throw new Error(`${path.basename(file)}: expected exactly 1 match, found ${count}, for:\n${find}`);
	}
	fs.writeFileSync(file, before.replace(find, () => replacement));
}

export function append(file, text) {
	fs.appendFileSync(file, text);
}

export function applyCommon(src, root) {
	const ov = path.join(root, 'overrides');

	// 1. Static adapter instead of Vercel's server adapter.
	fs.copyFileSync(path.join(ov, 'svelte.config.js'), path.join(src, 'svelte.config.js'));
	// 2. Vercel Analytics becomes a no-op: the app sends no telemetry.
	fs.copyFileSync(path.join(ov, 'vite.config.ts'), path.join(src, 'vite.config.ts'));
	fs.mkdirSync(path.join(src, 'desktop-overrides'), { recursive: true });
	fs.copyFileSync(
		path.join(ov, 'vercel-analytics-stub.js'),
		path.join(src, 'desktop-overrides', 'vercel-analytics-stub.js')
	);

	// 3. Share links point at the public site so a partner on the website can
	//    open them. (Paste one back in with File > Open Share Link from Clipboard.)
	replaceOnce(
		path.join(src, 'src', 'lib', 'models', 'sharingConnection.ts'),
		'const currentUrl = new URL(location.pathname, location.href);',
		"const currentUrl = location.protocol === 'flowerapp:' ? new URL('/app', 'https://debate-flow.vercel.app/') : new URL(location.pathname, location.href);"
	);

	// 4. Excel needs unique sheet names (case-insensitive). Two flows with the
	//    same name made "download as XLSX" fail silently; number the repeats.
	const fileTs = path.join(src, 'src', 'lib', 'models', 'file.ts');
	replaceOnce(
		fileTs,
		'function addSideDocToXlsxWorbook(',
		`function uniqueXlsxSheetName(wb: Workbook, wanted: string): string {
	let base = wanted.trim().replace(/^'+|'+$/g, '').trim();
	if (!base) base = 'Flow';
	base = base.substring(0, 31);
	const taken = new Set(wb.worksheets.map((ws) => ws.name.toLowerCase()));
	if (!taken.has(base.toLowerCase())) return base;
	for (let n = 2; ; n++) {
		const suffix = \` (\${n})\`;
		const candidate = base.substring(0, 31 - suffix.length).trimEnd() + suffix;
		if (!taken.has(candidate.toLowerCase())) return candidate;
	}
}

function addSideDocToXlsxWorbook(`
	);
	replaceOnce(fileTs, 'const ws = wb.addWorksheet("Notes");', 'const ws = wb.addWorksheet(uniqueXlsxSheetName(wb, "Notes"));');
	replaceOnce(fileTs, 'const ws = wb.addWorksheet(name);', 'const ws = wb.addWorksheet(uniqueXlsxSheetName(wb, name));');

	// 5. Save on close. Upstream saves at most once every 5 seconds, and a
	//    browser asks "are you sure?" to cover the gap. The shell calls this
	//    right before a window closes instead, so nothing typed is lost.
	const autoSave = path.join(src, 'src', 'lib', 'models', 'autoSave.ts');
	replaceOnce(
		autoSave,
		'import { replaceNodes } from "./nodeDecorateAction";',
		'import { replaceNodes } from "./nodeDecorateAction";\nimport { resolvePendingAction } from "./nodePendingAction";'
	);
	append(
		autoSave,
		`
export function forceSaveNodes(): boolean {
	resolvePendingAction($nodes);
	if (!isNodesWorthSaving($nodes)) return false;
	lastSaveTime = Date.now();
	saveNodes($nodes, $sideDocText);
	return true;
}
if (typeof window !== "undefined") {
	(window as any).__flowerBeforeClose = forceSaveNodes;
}
`
	);
}
