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
			{ name: 'AC', columns: ['AC', 'NC', '1AR', '2NR', '2AR'], starterBoxes: ['type here'], invert: false },
			{ name: 'NC', columns: ['NC', '1AR', '2NR', '2AR'], starterBoxes: ['type here'], invert: true },
			{ name: '1AR', columns: ['1AR', '2NR', '2AR'], starterBoxes: ['type here'], invert: false },
			{ name: '2NR', columns: ['2NR', '2AR'], starterBoxes: ['type here'], invert: true }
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
				(window as any).webkit?.messageHandlers?.flowerTimer?.postMessage('warn');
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
</script>`
	);
	replaceOnce(timers, '<div class="top">', '<div class="top" bind:this={panel}>');

	// 6. Unanswered arguments panel.
	fs.copyFileSync(path.join(root, 'pro', 'Unanswered.svelte'), path.join(comps, 'Unanswered.svelte'));

	// 7. New Round, Unanswered and Notes hooks for the shell's menus.
	const page = path.join(src, 'src', 'routes', 'app', '+page.svelte');
	replaceOnce(
		page,
		"\timport QuickSwitch from '$lib/components/QuickSwitch.svelte';",
		"\timport QuickSwitch from '$lib/components/QuickSwitch.svelte';\n\timport Unanswered from '$lib/components/Unanswered.svelte';\n\timport { forceSaveNodes, unsetFlowKey } from '$lib/models/autoSave';"
	);
	replaceOnce(
		page,
		"\timport { activeMouse, flowsChange, nodes, pendingAction, sideDocText } from '$lib/models/store';",
		"\timport { activeMouse, flowsChange, newNodes, nodes, pendingAction, sideDocText } from '$lib/models/store';"
	);
	replaceOnce(
		page,
		'\t\t(window as any).__flowerOpenJson = (text: string) => {',
		`\t\t(window as any).__vldNewRound = () => {
			if (
				$nodes.root.children.length > 0 &&
				!confirm('Start a new round? This round stays in Saved flows and the Flow Archive.')
			)
				return;
			forceSaveNodes();
			unsetFlowKey();
			blurFlow();
			replaceNodes(newNodes());
			$sideDocText = '';
			$selectedFlowId = null;
			const ac = getDebateStyleFlow('primary');
			const nc = getDebateStyleFlow('secondary');
			if (ac) addFlow(ac);
			if (nc) addFlow(nc);
			if ($nodes.root.children.length > 0) clickTab($nodes.root.children[0]);
		};
		(window as any).__vldUnanswered = () => {
			if (get(popups).some((p) => p.component === Unanswered)) return;
			openPopup(Unanswered, 'Unanswered arguments');
		};
		(window as any).__vldToggleNotes = () => {
			settings.setValue('showSideDoc', !settings.data.showSideDoc.value);
			settings.saveToLocalStorage();
		};
		(window as any).__vldSheets = () =>
			$nodes.root.children.map((id) => $nodes[id]?.value.columns.join(' '));
		(window as any).__flowerOpenJson = (text: string) => {`
	);

	// 8. A "new round" button above the sheet buttons.
	const addTab = path.join(comps, 'AddTab.svelte');
	replaceOnce(
		addTab,
		'\t<div class="buttons">\n\t\t{#each currentStyleTemplates as flow, index}',
		`\t<div class="buttons">
		<Button
			text="new round"
			icon="add"
			tooltip="start fresh AC and NC sheets (this round stays saved)"
			shortcut={['command', 'shift', 'n']}
			on:click={newRound}
		/>
		{#each currentStyleTemplates as flow, index}`
	);

	replaceOnce(
		addTab,
		'\t$: currentStyleTemplates = hasSwitch && switchSpeakers ? flippedTemplates : templates;\n</script>',
		'\t$: currentStyleTemplates = hasSwitch && switchSpeakers ? flippedTemplates : templates;\n\n\tfunction newRound() {\n\t\t(window as any).__vldNewRound?.();\n\t}\n</script>'
	);

	// 9. Shortcuts list: the real keys for new sheets, plus VLD FLOW's own.
	const shortcuts = path.join(comps, 'Shortcuts.svelte');
	replaceOnce(
		shortcuts,
		`				{ keys: ['commandControl', 'n'], description: 'Create new primary flow' },
				{ keys: ['commandControl', 'shift', 'n'], description: 'Create new secondary flow' },`,
		`				{ keys: ['control', 'n'], description: 'New AC sheet' },
				{ keys: ['control', 'shift', 'n'], description: 'New NC sheet' },`
	);
	replaceOnce(
		shortcuts,
		'\tconst groups: ShortcutGroup[] = [\n',
		`\tconst groups: ShortcutGroup[] = [
		{
			name: 'Mid-round',
			context: 'VLD FLOW menus, available anywhere',
			shortcuts: [
				{ keys: ['command', 'shift', 'n'], description: 'New round: fresh AC and NC sheets' },
				{ keys: ['command', 'k'], description: 'Jump to any flow or argument' },
				{ keys: ['command', 'u'], description: 'Unanswered and dropped arguments' },
				{ keys: ['command', 't'], description: 'Start or pause the speech timer' },
				{ keys: ['command', ']'], description: 'Next speech' },
				{ keys: ['command', '1'], description: 'Start or pause aff prep' },
				{ keys: ['command', '2'], description: 'Start or pause neg prep' },
				{ keys: ['command', 'j'], description: 'Show or hide the notes panel' }
			]
		},
`
	);
}
