#!/usr/bin/env node
// Builds Flower Lite and/or Flower Plus: upstream Flower (verified, pinned),
// patched, built with Vite, wrapped in a native Swift + WebKit shell, signed
// ad hoc, installed to ~/Applications next to (never over) Flower.app, then
// self-tested.
//
//   node build.mjs            build + install both
//   node build.mjs lite       one variant
//   node build.mjs --no-install
//   FLOWER_SKIP_SMOKE=1       skip the self-test

import { execFileSync, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { applyCommon } from './patches/common.mjs';
import { applyLite, applyPlus } from './patches/variants.mjs';

const ROOT = path.dirname(fileURLToPath(import.meta.url));
const WORK = path.join(ROOT, '.work');
const OUT = path.join(ROOT, 'dist');
const APPS = path.join(os.homedir(), 'Applications');
const PROTECTED = new Set(['Flower.app', 'Flower Debate.app']); // the Electron build's names

const VARIANTS = {
	lite: { name: 'Flower Lite', id: 'io.github.adhabnr-ux.flower-lite', plus: false, tint: null },
	plus: { name: 'Flower Plus', id: 'io.github.adhabnr-ux.flower-plus', plus: true, tint: [0.11, 0.42, 0.5] }
};

const args = process.argv.slice(2);
const install = !args.includes('--no-install');
const picked = args.filter((a) => !a.startsWith('--'));
const targets = picked.length ? picked : Object.keys(VARIANTS);
for (const t of targets) if (!VARIANTS[t]) fail(`unknown variant "${t}" (use lite or plus)`);

function step(msg) {
	console.log(`\n==> ${msg}`);
}
function fail(msg) {
	console.error(`\nERROR: ${msg}`);
	process.exit(1);
}
function run(cmd, argv, opts = {}) {
	execFileSync(cmd, argv, { stdio: 'inherit', ...opts });
}
function rm(p) {
	fs.rmSync(p, { recursive: true, force: true });
}

function buildWeb(key, v) {
	const src = path.join(WORK, key);
	step(`${v.name}: fetching and verifying upstream Flower`);
	run(process.execPath, [path.join(ROOT, 'scripts', 'fetch-upstream.mjs'), src]);

	step(`${v.name}: applying patches`);
	applyCommon(src, ROOT);
	if (v.plus) applyPlus(src, ROOT);
	else applyLite(src);

	step(`${v.name}: npm ci (lockfile, no install scripts)`);
	run('npm', ['ci', '--ignore-scripts', '--no-audit', '--no-fund', '--loglevel=error'], { cwd: src });

	step(`${v.name}: building web app`);
	run(process.execPath, [path.join(src, 'node_modules', '@sveltejs', 'kit', 'svelte-kit.js'), 'sync'], { cwd: src });
	run(process.execPath, [path.join(src, 'node_modules', 'vite', 'bin', 'vite.js'), 'build', '--logLevel', 'error'], {
		cwd: src
	});
	const web = path.join(src, 'build');
	for (const f of ['index.html', 'app.html']) if (!fs.existsSync(path.join(web, f))) fail(`build output is missing ${f}`);
	const version = fs
		.readFileSync(path.join(src, 'src', 'lib', 'models', 'version.ts'), 'utf8')
		.match(/CURRENT_VERSION[^"']*["'](\d+\.\d+\.\d+)["']/)?.[1] ?? '1.0.0';
	return { src, web, version };
}

function makeIcon(src, v, dest) {
	const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'flower-icon-'));
	const png = path.join(tmp, 'icon.png');
	run('swift', [path.join(ROOT, 'scripts', 'icon.swift'), path.join(src, 'static', 'favicon.png'), png, ...(v.tint ?? []).map(String)], {
		stdio: 'ignore'
	});
	const set = path.join(tmp, 'AppIcon.iconset');
	fs.mkdirSync(set);
	for (const size of [16, 32, 128, 256, 512]) {
		for (const scale of [1, 2]) {
			const px = String(size * scale);
			const name = scale === 1 ? `icon_${size}x${size}.png` : `icon_${size}x${size}@2x.png`;
			run('/usr/bin/sips', ['-z', px, px, png, '--out', path.join(set, name)], { stdio: 'ignore' });
		}
	}
	run('/usr/bin/iconutil', ['-c', 'icns', set, '-o', dest]);
	rm(tmp);
}

function plist(v, version) {
	const docTypes = v.plus
		? `	<key>CFBundleDocumentTypes</key>
	<array>
		<dict>
			<key>CFBundleTypeName</key><string>Flower flow</string>
			<key>CFBundleTypeRole</key><string>Viewer</string>
			<key>LSHandlerRank</key><string>Alternate</string>
			<key>LSItemContentTypes</key><array><string>public.json</string></array>
		</dict>
	</array>
`
		: '';
	return `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key><string>${v.name}</string>
	<key>CFBundleDisplayName</key><string>${v.name}</string>
	<key>CFBundleIdentifier</key><string>${v.id}</string>
	<key>CFBundleExecutable</key><string>${v.name}</string>
	<key>CFBundleIconFile</key><string>AppIcon</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>${version}</string>
	<key>CFBundleVersion</key><string>${version}</string>
	<key>LSMinimumSystemVersion</key><string>12.0</string>
	<key>LSApplicationCategoryType</key><string>public.app-category.education</string>
	<key>NSHighResolutionCapable</key><true/>
	<key>NSSupportsAutomaticGraphicsSwitching</key><true/>
	<key>NSHumanReadableCopyright</key><string>Flower by Ashwagandhae (GPL-3.0). Native shell: flower-alt.</string>
${docTypes}</dict>
</plist>
`;
}

function buildApp(key, v, web, src, version) {
	step(`${v.name}: compiling native shell`);
	const app = path.join(OUT, `${v.name}.app`);
	rm(app);
	const macos = path.join(app, 'Contents', 'MacOS');
	const res = path.join(app, 'Contents', 'Resources');
	fs.mkdirSync(macos, { recursive: true });
	fs.mkdirSync(res, { recursive: true });
	// Universal binary: runs natively on Apple Silicon and Intel Macs.
	const slices = [];
	for (const arch of ['arm64', 'x86_64']) {
		const out = path.join(WORK, `${key}-${arch}`);
		const flags = ['-O', '-target', `${arch}-apple-macos12.0`];
		if (v.plus) flags.push('-DPLUS');
		run('swiftc', [...flags, path.join(ROOT, 'shell', 'main.swift'), '-o', out]);
		slices.push(out);
	}
	run('/usr/bin/lipo', ['-create', ...slices, '-output', path.join(macos, v.name)]);
	fs.writeFileSync(path.join(app, 'Contents', 'Info.plist'), plist(v, version));
	fs.writeFileSync(path.join(app, 'Contents', 'PkgInfo'), 'APPL????');
	fs.cpSync(web, path.join(res, 'web'), { recursive: true });
	makeIcon(src, v, path.join(res, 'AppIcon.icns'));

	// Apple Silicon refuses to run unsigned code: sign ad hoc, locally.
	run('/usr/bin/codesign', ['--force', '--sign', '-', app], { stdio: 'ignore' });
	run('/usr/bin/codesign', ['--verify', '--strict', app]);
	return app;
}

function installApp(app, v) {
	const name = path.basename(app);
	if (PROTECTED.has(name)) fail(`refusing to install over ${name}`);
	const dest = path.join(APPS, name);
	if (fs.existsSync(dest)) {
		let existing = '';
		try {
			existing = execFileSync('/usr/bin/defaults', ['read', path.join(dest, 'Contents', 'Info'), 'CFBundleIdentifier'], {
				encoding: 'utf8'
			}).trim();
		} catch {}
		if (existing !== v.id) fail(`${dest} exists and is not ${v.name} (${existing || 'unknown'}); leaving it alone`);
	}
	fs.mkdirSync(APPS, { recursive: true });
	rm(dest);
	run('/usr/bin/ditto', [app, dest]);
	// Tell Launch Services about it so Spotlight and "Open With" see it.
	spawnSync('/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister', [
		'-f',
		dest
	]);
	return dest;
}

function smoke(app, v) {
	step(`${v.name}: self-test`);
	const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'flower-smoke-'));
	const resultFile = path.join(tmp, 'result.json');
	const res = spawnSync(path.join(app, 'Contents', 'MacOS', v.name), [], {
		env: { ...process.env, FLOWER_SMOKE_TEST: '1', FLOWER_SMOKE_RESULT: resultFile, FLOWER_ARCHIVE_DIR: path.join(tmp, 'archive') },
		encoding: 'utf8',
		timeout: 90_000
	});
	let result = null;
	try {
		result = JSON.parse(fs.readFileSync(resultFile, 'utf8'));
	} catch {}
	rm(tmp);
	console.log(JSON.stringify(result ?? { stdout: res.stdout, stderr: res.stderr?.slice(-2000) }, null, 2));
	if (res.status !== 0 || result?.ok !== true) fail(`${v.name} self-test failed`);
}

function du(p) {
	return execFileSync('/usr/bin/du', ['-sh', p], { encoding: 'utf8' }).split('\t')[0];
}

const [major, minor] = process.versions.node.split('.').map(Number);
if (major < 22 || (major === 22 && minor < 12)) fail(`Node.js 22.12+ required, found ${process.version}`);
if (process.platform !== 'darwin') fail('the native shell is macOS only');

fs.mkdirSync(OUT, { recursive: true });
for (const key of targets) {
	const v = VARIANTS[key];
	const { src, web, version } = buildWeb(key, v);
	const app = buildApp(key, v, web, src, version);
	if (process.env.FLOWER_SKIP_SMOKE !== '1') smoke(app, v);
	// Zip for GitHub Releases (ditto keeps the bundle's signature and symlinks).
	const zip = path.join(OUT, `${v.name.replace(' ', '-')}-mac.zip`);
	rm(zip);
	run('/usr/bin/ditto', ['-c', '-k', '--keepParent', app, zip]);
	if (install) {
		const dest = installApp(app, v);
		console.log(`\n${v.name} ${version} installed: ${dest} (${du(dest)})`);
	} else {
		console.log(`\n${v.name} ${version} built: ${app} (${du(app)})`);
	}
}
