#!/usr/bin/env node
// Downloads upstream Flower (github.com/Ashwagandhae/debate-flow) at the pinned
// commit into ./upstream and verifies every file against the pinned tree hash.
// Same pin and same hash algorithm as debate-flow-desktop/build/build.mjs.

import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const PINS = JSON.parse(fs.readFileSync(path.join(ROOT, 'pins.json'), 'utf8'));

function sha256File(file) {
	return createHash('sha256').update(fs.readFileSync(file)).digest('hex');
}

export function treeHash(root) {
	const entries = [];
	(function walk(dir) {
		for (const name of fs.readdirSync(dir)) {
			const full = path.join(dir, name);
			const rel = path.relative(root, full).split(path.sep).join('/');
			const st = fs.lstatSync(full);
			if (st.isSymbolicLink()) entries.push(`${rel}\0link:${fs.readlinkSync(full)}`);
			else if (st.isDirectory()) walk(full);
			else entries.push(`${rel}\0${sha256File(full)}`);
		}
	})(root);
	entries.sort();
	return createHash('sha256').update(entries.join('\n')).digest('hex');
}

const up = PINS.upstream;
const dest = path.resolve(process.argv[2] || path.join(ROOT, 'upstream'));
const tarball = path.join(ROOT, '.cache', `flower-${up.commit.slice(0, 7)}.tar.gz`);

fs.rmSync(dest, { recursive: true, force: true });
fs.mkdirSync(dest, { recursive: true });
fs.mkdirSync(path.dirname(tarball), { recursive: true });

if (!fs.existsSync(tarball)) {
	const res = await fetch(`https://codeload.github.com/${up.repo}/tar.gz/${up.commit}`);
	if (!res.ok) throw new Error(`download failed: HTTP ${res.status}`);
	fs.writeFileSync(tarball, Buffer.from(await res.arrayBuffer()));
}
execFileSync('tar', ['-xzf', tarball, '-C', dest, '--strip-components=1']);

const got = treeHash(dest);
if (got !== up.treeSha256) {
	fs.rmSync(dest, { recursive: true, force: true });
	console.error(`Flower source does not match the pinned checksum.\n  expected ${up.treeSha256}\n  got      ${got}`);
	process.exit(1);
}
console.log(`verified ${up.repo}@${up.commit.slice(0, 7)} (tree sha256 ${got.slice(0, 16)}...)`);
