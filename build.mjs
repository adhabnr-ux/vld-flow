#!/usr/bin/env node
// Builds VLD FLOW (Flower locked to varsity LD): upstream Flower (verified, pinned),
// patched, built with Vite, wrapped in a native Swift + WebKit shell, signed
// ad hoc, installed to ~/Applications next to (never over) Flower.app, then
// self-tested.
//
//   node build.mjs            build, self-test, zip and install
//   node build.mjs --no-install
//   FLOWER_SKIP_SMOKE=1       skip the self-test

import { execFileSync, spawnSync } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { applyCommon } from './patches/common.mjs';
import { applyPro } from './patches/pro.mjs';
import { applyLD } from './patches/ld.mjs';

const ROOT = path.dirname(fileURLToPath(import.meta.url));
const WORK = path.join(ROOT, '.work');
const OUT = path.join(ROOT, 'dist');
const APPS = path.join(os.homedir(), 'Applications');
const PROTECTED = new Set(['Flower.app', 'Flower Debate.app']); // the Electron build's names

const VARIANTS = {
	pro: { name: 'VLD FLOW', id: 'io.github.adhabnr-ux.vld-flow' }
};

const args = process.argv.slice(2);
const install = !args.includes('--no-install');
const targets = Object.keys(VARIANTS);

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
	applyPro(src, ROOT);
	applyLD(src, ROOT);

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

function renderIcon(png) {
	const assets = path.join(ROOT, 'assets');
	run('swift', [path.join(ROOT, 'scripts', 'icon.swift'), path.join(assets, 'lincoln-1858.png'), path.join(assets, 'stephen-douglas.jpg'), png], {
		stdio: 'ignore'
	});
}

function makeIcon(src, v, dest) {
	const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'flower-icon-'));
	const png = path.join(tmp, 'icon.png');
	renderIcon(png);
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
	const docTypes = `	<key>CFBundleDocumentTypes</key>
	<array>
		<dict>
			<key>CFBundleTypeName</key><string>Flower flow</string>
			<key>CFBundleTypeRole</key><string>Viewer</string>
			<key>LSHandlerRank</key><string>Alternate</string>
			<key>LSItemContentTypes</key><array><string>public.json</string></array>
		</dict>
	</array>
`;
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
	<key>NSHumanReadableCopyright</key><string>VLD FLOW, built on Flower by Ashwagandhae (GPL-3.0).</string>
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

// The browser version (Windows, Chromebook, any computer with Chrome or Edge):
// the same web build, opened straight to the app, installable, and cached so it
// keeps working with no internet once it has loaded once.
function buildSite(v, web, version) {
	step(`${v.name}: browser version`);
	const site = path.join(OUT, 'web');
	rm(site);
	fs.cpSync(web, site, { recursive: true });
	// The landing page is upstream Flower's ad; the site opens the app itself.
	fs.writeFileSync(
		path.join(site, 'index.html'),
		`<!doctype html><meta charset="utf-8"><title>${v.name}</title><meta http-equiv="refresh" content="0; url=./app"><script>location.replace('./app' + location.hash)</script><a href="./app">Open ${v.name}</a>\n`
	);
	fs.writeFileSync(path.join(site, '.nojekyll'), '');
	const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'flower-icon-'));
	const png = path.join(tmp, 'icon.png');
	renderIcon(png);
	for (const px of [192, 512]) run('/usr/bin/sips', ['-z', String(px), String(px), png, '--out', path.join(site, `icon-${px}.png`)], { stdio: 'ignore' });
	rm(tmp);
	fs.writeFileSync(
		path.join(site, 'manifest.webmanifest'),
		JSON.stringify(
			{
				name: v.name,
				short_name: v.name,
				description: 'Flowing app for varsity Lincoln-Douglas debate, built on Flower.',
				start_url: './app',
				scope: './',
				display: 'standalone',
				background_color: '#0f1a38',
				theme_color: '#0f1a38',
				icons: [192, 512].map((px) => ({ src: `icon-${px}.png`, sizes: `${px}x${px}`, type: 'image/png' }))
			},
			null,
			2
		)
	);
	// Offline: precache every file, keyed by a hash of the whole build, so a
	// new release replaces the old cache in one step.
	const files = [];
	(function walk(dir) {
		for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
			const p = path.join(dir, e.name);
			if (e.isDirectory()) walk(p);
			else if (!e.name.startsWith('.') && e.name !== 'sw.js') files.push(path.relative(site, p).split(path.sep).join('/'));
		}
	})(site);
	const hash = crypto.createHash('sha256');
	for (const f of files.sort()) hash.update(f).update(fs.readFileSync(path.join(site, f)));
	const urls = ['./', './app', ...files.filter((f) => !/^(index|app)\.html$/.test(f)).map((f) => './' + f)];
	fs.writeFileSync(
		path.join(site, 'sw.js'),
		fs.readFileSync(path.join(ROOT, 'web', 'sw.js'), 'utf8')
			.replace('__CACHE__', `vld-flow-${version}-${hash.digest('hex').slice(0, 12)}`)
			.replace('__URLS__', JSON.stringify(urls))
	);
	const appHtml = path.join(site, 'app.html');
	const head = `		<link rel="manifest" href="./manifest.webmanifest" />
		<meta name="theme-color" content="#0f1a38" />
		<link rel="apple-touch-icon" href="./icon-192.png" />
		<script>if ('serviceWorker' in navigator) addEventListener('load', () => navigator.serviceWorker.register('./sw.js').catch(() => {}));</script>
`;
	const html = fs.readFileSync(appHtml, 'utf8');
	if (!html.includes('</head>')) fail('app.html has no </head>');
	fs.writeFileSync(appHtml, html.replace('</head>', head + '\t</head>'));
	return site;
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
	const site = buildSite(v, web, version);
	console.log(`browser version: ${site} (${du(site)})`);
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
