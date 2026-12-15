// VLD FLOW: lock Flower to Varsity Lincoln-Douglas (TOC circuit) and add the
// mid-round tools. Runs after patches/pro.mjs.

import fs from 'node:fs';
import path from 'node:path';
import { replaceOnce } from './common.mjs';

function replaceBlockOnce(file, startMarker, endMarker, replacement) {
	const s = fs.readFileSync(file, 'utf8');
	const start = s.indexOf(startMarker);
	if (start < 0 || s.indexOf(startMarker, start + 1) >= 0) throw new Error(`${path.basename(file)}: start marker not unique`);
	const end = s.indexOf(endMarker, start);
	if (end < 0) throw new Error(`${path.basename(file)}: end marker not found`);
	fs.writeFileSync(file, s.slice(0, start) + replacement + s.slice(end + endMarker.length));
}

// Varsity LD on the national circuit: 6-3-7-3-4-6-3, 4 minutes prep each.
const LD_STYLE = `	lincolnDouglas: {
		flows: [
			{ name: '1AC', columns: ['AC', 'NC', '1AR', '2NR', '2AR'], starterBoxes: ['type here'], invert: false },
			{ name: '1NC', columns: ['NC', '1AR', '2NR', '2AR'], starterBoxes: ['type here'], invert: true }
		],
		timerSpeeches: [
			{ name: 'AC', time: 6 * 60 * 1000, secondary: false },
			{ name: 'CX', time: 3 * 60 * 1000, secondary: true },
			{ name: 'NC', time: 7 * 60 * 1000, secondary: true },
			{ name: 'CX', time: 3 * 60 * 1000, secondary: false },
			{ name: '1AR', time: 4 * 60 * 1000, secondary: false },
			{ name: '2NR', time: 6 * 60 * 1000, secondary: true },
			{ name: '2AR', time: 3 * 60 * 1000, secondary: false }
		],
		prepTime: 4 * 60 * 1000
	},`;

export function applyLD(src, root) {
	const lib = path.join(src, 'src', 'lib');
	const models = path.join(lib, 'models');
	const comps = path.join(lib, 'components');

	// 1. One debate style, and it is Varsity LD.
	const style = path.join(models, 'debateStyle.ts');
	replaceBlockOnce(style, '\tlincolnDouglas: {', '\t\tprepTime: 4 * 60 * 1000\n\t},', LD_STYLE);
	replaceOnce(
		style,
		'return debateStyles[debateStyleMap[settings.data.debateStyle.value as number]];',
		'return debateStyles.lincolnDouglas;'
	);

	// 2. Settings: LD is fixed. Hide the style pickers, and never let an
	//    imported or randomized settings file switch away from LD.
	const settingsTs = path.join(models, 'settings.ts');
	replaceOnce(
		settingsTs,
		"\tdebateStyle: {\n\t\tname: 'Debate style',\n\t\ttype: 'radio',\n\t\tvalue: 0,\n\t\tauto: 0,",
		"\tdebateStyle: {\n\t\tname: 'Debate style',\n\t\ttype: 'radio',\n\t\tvalue: 2,\n\t\tauto: 2,"
	);
	replaceOnce(settingsTs, "\t\t\t'debateStyle',\n\t\t\t'LDSubstyle',\n", '');
	replaceOnce(
		settingsTs,
		'\t\t\t\tif (this.data[key] == null) {\n\t\t\t\t\tcontinue;\n\t\t\t\t}',
		"\t\t\t\tif (this.data[key] == null) {\n\t\t\t\t\tcontinue;\n\t\t\t\t}\n\t\t\t\tif (key === 'debateStyle' || key === 'LDSubstyle') continue;"
	);
	replaceOnce(
		settingsTs,
		'\t\tfor (const key in this.data) {\n\t\t\tconst setting = this.data[key];',
		"\t\tfor (const key in this.data) {\n\t\t\tif (key === 'debateStyle' || key === 'LDSubstyle') continue;\n\t\t\tconst setting = this.data[key];"
	);

	// 3. Name and description.
	const layout = path.join(src, 'src', 'routes', '+layout.svelte');
	replaceOnce(layout, '<title>Flower: Debate Flowing App</title>', '<title>VLD FLOW</title>');
	replaceOnce(
		layout,
		'content="App for flowing in competitive debate, better than Excel or Google Sheets. Supports Policy, Lincoln-Douglas, Public Forum, Congress, and World Schools debate."',
		'content="Flowing app for varsity Lincoln-Douglas debate, built on Flower."'
	);

	// 4. 30-second warning on every timer (the end-of-time alert is in pro.mjs).
	const time = path.join(comps, 'Time.svelte');
	replaceOnce(time, '\tlet alerted = false;', '\tlet alerted = false;\n\tlet warned = false;');
	replaceOnce(time, '\t\talerted = false;\n', '\t\talerted = false;\n\t\twarned = false;\n');
	replaceOnce(
		time,
		'\t\t\ttime = state.ogTime - (Date.now() - state.startTime);\n',
		`\t\t\ttime = state.ogTime - (Date.now() - state.startTime);
			if (!warned && state.ogTime > 30000 && time <= 30000 && time > 0) {
				warned = true;
				timerAlert('warn');
			}
`
	);

	// 5. Keyboard control of the timers: speech, next speech, aff prep, neg prep.
	const timers = path.join(comps, 'Timers.svelte');
	replaceOnce(timers, "\timport { onDestroy, tick } from 'svelte';", "\timport { onDestroy, onMount, tick } from 'svelte';");
	replaceOnce(
		timers,
		'\tresetStates();\n</script>',
		`\tresetStates();

	// Driven from the Timer menu. Opens the timer panel if it's closed, then
	// presses the same buttons you would.
	let panel: HTMLDivElement;
	async function control(which: 'speech' | 'next' | 'aff' | 'neg') {
		if (!showTimers) {
			showTimers = true;
			await tick();
		}
		if (which === 'next') {
			const buttons = panel.querySelector('.over')?.querySelectorAll('button');
			buttons?.[buttons.length - 1]?.click();
			return;
		}
		const inputs = [...panel.querySelectorAll('input.minutes')];
		const input = which === 'speech' ? inputs[inputs.length - 1] : which === 'aff' ? inputs[0] : inputs[1];
		if (!input || (which !== 'speech' && inputs.length < 3)) return;
		(input.closest('.time')?.parentElement?.querySelector('button') as HTMLButtonElement | null)?.click();
	}
	onMount(() => {
		(window as any).__vldTimer = control;
	});
	// Read by the speech checklist.
	$: (window as any).__vldSpeech = {
		name: debateStyle?.timerSpeeches[states.speech.resetTimeIndex]?.name,
		index: states.speech.resetTimeIndex,
		time: states.speech.time,
		running: states.speech.state.name === 'running'
	};
</script>`
	);
	replaceOnce(timers, '<div class="top">', '<div class="top" bind:this={panel}>');

	// 6. LD model shared by the panels, and the panels themselves.
	fs.copyFileSync(path.join(root, 'pro', 'ld.ts'), path.join(models, 'ld.ts'));
	fs.copyFileSync(path.join(root, 'pro', 'web.ts'), path.join(models, 'web.ts'));
	for (const c of ['Unanswered.svelte', 'RoundSetup.svelte', 'SpeechChecklist.svelte']) {
		fs.copyFileSync(path.join(root, 'pro', c), path.join(comps, c));
	}

	// 6b. VLD FLOW opens nothing but LD: refuse other formats' saved flows.
	const autoSave = path.join(models, 'autoSave.ts');
	replaceOnce(
		autoSave,
		'import { resolvePendingAction } from "./nodePendingAction";',
		'import { resolvePendingAction } from "./nodePendingAction";\nimport { isLDNodes, NOT_LD_MESSAGE } from "./ld";\nimport { NATIVE } from "./web";'
	);
	replaceOnce(
		autoSave,
		'	const loaded = loadNodes(nodesObj);\n',
		'	const loaded = loadNodes(nodesObj);\n	if (!isLDNodes(loaded.nodes)) {\n		alert(NOT_LD_MESSAGE + (NATIVE ? " Its file is in File › Show Flow Archive if you need it." : ""));\n		return;\n	}\n'
	);

	// 7. New Round, Unanswered and Notes hooks for the shell's menus.
	const page = path.join(src, 'src', 'routes', 'app', '+page.svelte');
	replaceOnce(
		page,
		"\timport QuickSwitch from '$lib/components/QuickSwitch.svelte';",
		"\timport QuickSwitch from '$lib/components/QuickSwitch.svelte';\n\timport Unanswered from '$lib/components/Unanswered.svelte';\n\timport RoundSetup from '$lib/components/RoundSetup.svelte';\n\timport SpeechChecklist from '$lib/components/SpeechChecklist.svelte';\n\timport { isLDNodes, loadRound, NOT_LD_MESSAGE, roundTitle, saveRound, type RoundInfo } from '$lib/models/ld';\n\timport { forceSaveNodes, unsetFlowKey } from '$lib/models/autoSave';"
	);
	replaceOnce(
		page,
		"\timport { activeMouse, flowsChange, nodes, pendingAction, sideDocText } from '$lib/models/store';",
		"\timport { activeMouse, flowsChange, newNodes, nodes, pendingAction, sideDocText } from '$lib/models/store';"
	);
	replaceOnce(
		page,
		'\t\t(window as any).__flowerOpenJson = (text: string) => {',
		`\t\tconst openOnce = (component: any, title: string) => {
			if (get(popups).some((p) => p.component === component)) return;
			openPopup(component, title);
		};
		document.title = roundTitle(loadRound());
		(window as any).__vldNewRound = () => openOnce(RoundSetup, 'New round');
		(window as any).__vldStartRound = (info: RoundInfo) => {
			forceSaveNodes();
			unsetFlowKey();
			blurFlow();
			replaceNodes(newNodes());
			const lines = [
				info.round.trim() && \`Round: \${info.round.trim()}\`,
				\`Side: \${info.side === 'aff' ? 'Aff' : 'Neg'}\`,
				info.opponent.trim() && \`Opponent: \${info.opponent.trim()}\`,
				info.judge.trim() && \`Judge: \${info.judge.trim()}\`
			].filter(Boolean);
			$sideDocText = lines.join('\\n') + '\\n\\n';
			$selectedFlowId = null;
			const ac = getDebateStyleFlow('primary');
			const nc = getDebateStyleFlow('secondary');
			if (ac) addFlow(ac);
			if (nc) addFlow(nc);
			if ($nodes.root.children.length > 0) clickTab($nodes.root.children[0]);
			saveRound(info);
			document.title = roundTitle(info);
		};
		(window as any).__vldMyPrep = () => {
			const r = loadRound();
			if (!r) {
				openPopup(Message, 'Your prep', {
					message: \`Pick your side when you start the round (\${NEW_ROUND_PATH}), then \${KEYS.prep} runs your prep.\`
				});
				return;
			}
			(window as any).__vldTimer?.(r.side);
		};
		(window as any).__vldChecklist = () => openOnce(SpeechChecklist, 'Speech checklist');
		(window as any).__vldUnanswered = () => {
			if (get(popups).some((p) => p.component === Unanswered)) return;
			openPopup(Unanswered, 'Unanswered arguments');
		};
		(window as any).__vldSheets = () =>
			$nodes.root.children.map((id) => $nodes[id]?.value.columns.join(' '));
		(window as any).__flowerOpenJson = (text: string) => {`
	);

	replaceOnce(
		page,
		"\t\tif (loaded != null) {\n\t\t\tif (!unsavedChanges ||",
		"\t\tif (loaded != null && !isLDNodes(loaded.nodes)) {\n\t\t\topenPopup(Message, 'File Message', { message: NOT_LD_MESSAGE, error: true });\n\t\t\treturn;\n\t\t}\n\t\tif (loaded != null) {\n\t\t\tif (!unsavedChanges ||"
	);

	// 9. Shortcuts list: the real keys for new sheets, plus VLD FLOW's own.
	const shortcuts = path.join(comps, 'Shortcuts.svelte');
	replaceOnce(
		shortcuts,
		`				{ keys: ['commandControl', 'n'], description: 'Create new primary flow' },
				{ keys: ['commandControl', 'shift', 'n'], description: 'Create new secondary flow' },`,
		`				{ keys: ['control', 'n'], description: 'New 1AC sheet' },
				{ keys: ['control', 'shift', 'n'], description: 'New 1NC sheet' },`
	);
	replaceOnce(
		shortcuts,
		'\tconst groups: ShortcutGroup[] = [\n',
		`\tconst groups: ShortcutGroup[] = [
		{
			name: 'Mid-round',
			context: 'VLD FLOW menus, available anywhere',
			shortcuts: [
				{ keys: ['command', 'shift', 'n'], description: 'New round: pick your side, fresh AC and NC sheets' },
				{ keys: ['command', 'l'], description: 'Speech checklist: answer, extend, watch' },
				{ keys: ['command', 'p'], description: 'Start or pause your prep' },
				{ keys: ['command', 'k'], description: 'Jump to any flow or argument' },
				{ keys: ['command', 'u'], description: 'Unanswered and dropped arguments' },
				{ keys: ['command', 't'], description: 'Start or pause the speech timer' },
				{ keys: ['command', ']'], description: 'Next speech' },
				{ keys: ['command', '1'], description: 'Start or pause aff prep' },
				{ keys: ['command', '2'], description: 'Start or pause neg prep' }
			]
		},
`
	);

	// 10. No settings at all: defaults only, notes always open. The gear button,
	//     the settings popup, settings files and saved settings are all gone.
	replaceOnce(
		settingsTs,
		"\tshowSideDoc: {\n\t\tname: 'Show notes doc',\n\t\tvalue: false,\n\t\tauto: false,",
		"\tshowSideDoc: {\n\t\tname: 'Show notes doc',\n\t\tvalue: true,\n\t\tauto: true,"
	);
	replaceOnce(
		settingsTs,
		"\tloadFromLocalStorage() {\n\t\tconst settingsData = localStorage.getItem('settings');",
		"\tloadFromLocalStorage() {\n\t\tlocalStorage.removeItem('settings');\n\t\treturn;\n\t\tconst settingsData = localStorage.getItem('settings');"
	);
	replaceOnce(
		settingsTs,
		"\tsaveToLocalStorage() {\n\t\tconst jsonData = this.convertSettingsToJson();\n\t\tlocalStorage.setItem('settings', jsonData);",
		"\tsaveToLocalStorage() {\n\t\treturn;"
	);
	replaceOnce(page, "\timport Settings from '$lib/components/Settings.svelte';\n", '');
	replaceOnce(
		page,
		`						{
							icon: 'gear',
							onclick: () => openPopup(Settings, 'Settings'),
							tooltip: 'settings',
							tutorialHighlight: 2
						},
`,
		''
	);
	replaceOnce(
		page,
		"\t\tif (dataObj['isSettings']) {\n\t\t\timportSettingsJson(dataObj);\n\t\t\treturn;\n\t\t}",
		"\t\tif (dataObj['isSettings']) {\n\t\t\topenPopup(Message, 'File Message', { message: 'VLD FLOW has no settings, so settings files can’t be opened.', error: true });\n\t\t\treturn;\n\t\t}"
	);
	const tutorial = path.join(comps, 'Tutorial.svelte');
	replaceOnce(
		tutorial,
		`				{#if $tutorialStep > 1}
					<span in:tutorialSpan>
						to open <span class="primary">settings</span>,
					</span>
				{/if}
`,
		''
	);
	replaceOnce(
		tutorial,
		`				<div class="instruction" in:tutorialSpan={{ delay: delay * 4 }}>
					<Icon name="gear" />
					<p>
						click on <span class="primary">settings</span> to customize
					</p>
				</div>
`,
		''
	);

	// 11. The sidebar's top row is only the file button: no help, no share.
	replaceOnce(
		page,
		`						{
							icon: 'link',
							onclick: () => openPopup(Help, 'Help'),
							tooltip: $isChangelogVersionCurrent ? 'help' : 'new updates',
							tutorialHighlight: 1,
							notification: !$isChangelogVersionCurrent
						},
`,
		''
	);
	replaceOnce(
		page,
		`,
						{
							icon: 'people',
							onclick: () => openPopup(Share, 'Share'),
							tooltip: 'share',
							tutorialHighlight: 4
						}
`,
		'\n'
	);
	replaceOnce(
		tutorial,
		`				<span>
					click to go <span class="primary">home</span>,
				</span>
`,
		''
	);
	replaceOnce(
		tutorial,
		`						to <span class="secondary">download/upload</span>,`,
		`						click to <span class="secondary">download/upload</span>`
	);
	replaceOnce(
		tutorial,
		`				{#if $tutorialStep > 3}
					<span in:tutorialSpan>
						and to <span class="secondary">share</span>
					</span>
				{/if}
`,
		''
	);

	// 12. No toolbar above the flow (undo/redo, add box, delete, extend,
	// strikethrough, bold, collapse). Keyboard shortcuts still work; the
	// title takes the freed column.
	replaceOnce(page, "\timport BoxControl from '$lib/components/BoxControl.svelte';\n", '');
	replaceOnce(
		page,
		`					<div class="box-control">
						<BoxControl flowId={$selectedFlowId} />
					</div>
`,
		''
	);
	replaceOnce(page, `'sidebar title box-control'\n`, `'sidebar title title'\n`);
	replaceOnce(page, `'sidebar title box-control side-doc'`, `'sidebar title title side-doc'`);
	// :has() needs Safari 15.4; the notes panel is always open whenever a flow
	// is, so "not on the start screen" is the same test and works on macOS 12.0.
	replaceOnce(page, '.grid:has(.side-doc) {', '.grid:not(.showPrelude) {');
	replaceOnce(
		page,
		`	.box-control {
		background: var(--background);
		border-radius: var(--border-radius);
		width: 100%;
		grid-area: box-control;
		height: var(--title-height);
	}
`,
		''
	);

	// 13. Browser build (Windows, Chromebook). Same app; where the Mac shell's
	//     menu bar isn't there, the File popup carries the round tools and
	//     pro/web.ts adds keyboard shortcuts and a Web Audio timer chime.
	replaceOnce(time, "\timport { onDestroy } from 'svelte';\n", "\timport { onDestroy } from 'svelte';\n\timport { timerAlert } from '$lib/models/web';\n");
	replaceOnce(
		path.join(comps, 'SavedFlows.svelte'),
		"\timport Button from './Button.svelte';\n",
		"\timport Button from './Button.svelte';\n\timport { ARCHIVE_NOTE } from '$lib/models/web';\n"
	);
	replaceOnce(
		page,
		"\timport RoundSetup from '$lib/components/RoundSetup.svelte';\n",
		"\timport RoundSetup from '$lib/components/RoundSetup.svelte';\n\timport { installWebShortcuts, KEYS, NEW_ROUND_PATH } from '$lib/models/web';\n"
	);
	replaceOnce(page, "\t\twindow.addEventListener(\n\t\t\t'dragover',", "\t\tinstallWebShortcuts();\n\t\twindow.addEventListener(\n\t\t\t'dragover',");
	const fileMenu = path.join(comps, 'DownloadUpload.svelte');
	replaceOnce(
		fileMenu,
		"\timport { resolvePendingAction } from '$lib/models/nodePendingAction';\n",
		`	import { resolvePendingAction } from '$lib/models/nodePendingAction';
	import { KEYS, NATIVE } from '$lib/models/web';

	// The Mac app has these in its menu bar; a browser has no menu bar.
	const roundTools = [
		{ icon: 'add', text: 'New round', key: KEYS.newRound, run: '__vldNewRound' },
		{ icon: 'check', text: 'Speech checklist', key: KEYS.checklist, run: '__vldChecklist' },
		{ icon: 'eye', text: 'Unanswered arguments', key: KEYS.unanswered, run: '__vldUnanswered' },
		{ icon: 'arrowRight', text: 'Jump to flow', key: KEYS.jump, run: '__flowerQuickSwitch' }
	];
	function runTool(name: string) {
		closePopup();
		setTimeout(() => (window as any)[name]?.(), 0);
	}
`
	);
	replaceOnce(
		fileMenu,
		'\t\t<p>Or drag and drop a JSON file anywhere in this window</p>\n\t</section>\n',
		`		<p>Or drag and drop a JSON file anywhere in this window</p>
	</section>
	{#if !NATIVE}
		<section class="round">
			{#each roundTools as tool}
				<div class="tool">
					<Button icon={tool.icon} text={tool.text} tooltip={tool.key} tooltipLayout="top" on:click={() => runTool(tool.run)} />
					<span class="key">{tool.key}</span>
				</div>
			{/each}
		</section>
	{/if}
`
	);
	replaceOnce(
		fileMenu,
		'\t.upload {\n\t\tbackground: var(--background-secondary);\n\t}\n',
		`	.upload {
		background: var(--background-secondary);
	}
	.round {
		grid-column: 1 / -1;
		padding-top: var(--padding-big);
		display: grid;
		grid-template-columns: 1fr 1fr;
		align-items: start;
	}
	.tool {
		display: flex;
		flex-direction: column;
		align-items: center;
		gap: calc(var(--padding) / 2);
	}
	.key {
		color: var(--color-subtle);
	}
`
	);
}
