<script lang="ts">
	// VLD FLOW: every argument on the flow with no response yet.
	// "Dropped" means the next speech on that sheet already happened and
	// didn't answer it; everything else is still waiting for its answer.
	import { onMount, tick } from 'svelte';
	import { nodes } from '$lib/models/store';
	import { focusId, selectedFlowId } from '$lib/models/focus';
	import type { BoxId, FlowId, Nodes } from '$lib/models/node';

	export let closePopup: () => void;

	type Item = {
		flowId: FlowId;
		boxId: BoxId;
		sheet: string;
		madeIn: string;
		answerIn: string;
		neg: boolean;
		dropped: boolean;
		text: string;
	};
	type Group = { title: string; dropped: boolean; items: Item[] };
	type Side = 'both' | 'aff' | 'neg';

	let side: Side = 'both';
	let active = 0;
	let list: HTMLDivElement;
	let top: HTMLDivElement;

	onMount(() => top?.focus());

	function hasContent(n: Nodes, id: BoxId): boolean {
		const v = n[id]?.value;
		return !!v && v.tag === 'box' && (v.isExtension === true || v.content.trim() !== '');
	}

	function collect(n: Nodes): Item[] {
		const items: Item[] = [];
		n.root.children.forEach((flowId, i) => {
			const flow = n[flowId];
			if (!flow) return;
			const cols = flow.value.columns;
			const sheet = flow.value.content.trim() || `${cols[0]} sheet ${i + 1}`;
			// Which columns (speeches) already have something written on this sheet.
			const spoken = new Set<number>();
			const all: BoxId[] = [];
			const stack = [...(flow.children as BoxId[])];
			while (stack.length) {
				const id = stack.pop() as BoxId;
				const box = n[id];
				if (!box || box.value.tag !== 'box') continue;
				all.push(id);
				if (hasContent(n, id)) spoken.add(box.level - 1);
				stack.push(...(box.children as BoxId[]));
			}
			for (const id of all) {
				const box = n[id];
				if (!box || box.value.tag !== 'box') continue;
				const v = box.value;
				const c = box.level - 1;
				if (v.isExtension || v.crossed || v.empty || v.content.trim() === '') continue;
				if (c >= cols.length - 1) continue; // final speech: nothing answers it
				if ((box.children as BoxId[]).some((ch) => hasContent(n, ch))) continue;
				items.push({
					flowId,
					boxId: id,
					sheet,
					madeIn: cols[c],
					answerIn: cols[c + 1],
					neg: c % 2 === 1 ? !flow.value.invert : flow.value.invert,
					dropped: spoken.has(c + 1),
					text: v.content.trim()
				});
			}
		});
		return items;
	}

	function group(items: Item[], side: Side): Group[] {
		const shown = items.filter((it) => side === 'both' || (side === 'neg') === it.neg);
		const groups: Group[] = [];
		const dropped = shown.filter((it) => it.dropped);
		if (dropped.length) groups.push({ title: 'Dropped', dropped: true, items: dropped });
		const waiting = new Map<string, Item[]>();
		for (const it of shown.filter((it) => !it.dropped)) {
			if (!waiting.has(it.answerIn)) waiting.set(it.answerIn, []);
			waiting.get(it.answerIn)!.push(it);
		}
		for (const [speech, its] of waiting) groups.push({ title: `Needs an answer in the ${speech}`, dropped: false, items: its });
		return groups;
	}

	$: items = collect($nodes);
	$: groups = group(items, side);
	$: flat = groups.flatMap((g) => g.items);
	$: side, (active = 0);

	function go(it: Item) {
		closePopup();
		$focusId = null;
		$selectedFlowId = it.flowId;
		$focusId = it.boxId;
	}

	async function keydown(e: KeyboardEvent) {
		if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
			e.preventDefault();
			if (!flat.length) return;
			active = (active + (e.key === 'ArrowDown' ? 1 : -1) + flat.length) % flat.length;
			await tick();
			list?.querySelector('.active')?.scrollIntoView({ block: 'nearest' });
		} else if (e.key === 'Enter' && flat[active]) {
			e.preventDefault();
			go(flat[active]);
		}
	}

	const sides: { key: Side; label: string }[] = [
		{ key: 'both', label: 'both sides' },
		{ key: 'aff', label: 'aff args' },
		{ key: 'neg', label: 'neg args' }
	];
</script>

<!-- svelte-ignore a11y-no-noninteractive-tabindex -->
<div class="top" bind:this={top} tabindex="0" on:keydown={keydown}>
	<div class="sides" role="tablist">
		{#each sides as s}
			<button class="side" class:on={side === s.key} role="tab" aria-selected={side === s.key} on:click={() => (side = s.key)}
				>{s.label}</button
			>
		{/each}
	</div>
	<div class="results" bind:this={list}>
		{#each groups as g}
			<p class="heading" class:dropped={g.dropped}>{g.title} <span class="count">{g.items.length}</span></p>
			{#each g.items as it (it.boxId)}
				{@const index = flat.indexOf(it)}
				<button
					class="row"
					class:active={index === active}
					data-answer-in={it.answerIn}
					on:mousemove={() => (active = index)}
					on:click={() => go(it)}
				>
					<span class="chip" class:palette-accent={!it.neg} class:palette-accent-secondary={it.neg}
						>{it.neg ? 'neg' : 'aff'} · {it.madeIn} · {it.sheet}</span
					>
					<span class="text">{it.text.length > 160 ? it.text.slice(0, 160) + '…' : it.text}</span>
				</button>
			{/each}
		{:else}
			<p class="empty">
				{#if $nodes.root.children.length === 0}
					No flows yet. Start a round with the new round button.
				{:else}
					Every argument on the flow has an answer.
				{/if}
			</p>
		{/each}
	</div>
	<p class="hint">↑ ↓ to choose, Enter to jump to it, Esc to close. Crossed-out arguments are skipped.</p>
</div>

<style>
	.top {
		width: min(calc(100vw - var(--padding) * 4), 600px);
		padding: var(--padding-big);
		padding-top: calc(var(--button-size) + var(--padding) * 3);
		box-sizing: border-box;
		display: flex;
		flex-direction: column;
		gap: var(--padding);
		outline: none;
	}
	.sides {
		display: flex;
		gap: var(--padding-small);
		padding: var(--padding-small);
		background: var(--background-indent);
		border-radius: var(--border-radius);
		align-self: flex-start;
	}
	.side {
		border: none;
		background: none;
		color: var(--text-weak);
		padding: var(--padding-small) var(--padding);
		border-radius: var(--border-radius-small);
		cursor: pointer;
		transition: background var(--transition-speed, 150ms), color var(--transition-speed, 150ms);
	}
	.side:hover {
		color: var(--text);
	}
	.side.on {
		background: var(--background);
		color: var(--text);
		font-weight: var(--font-weight-bold);
	}
	.results {
		max-height: min(55vh, 460px);
		overflow-y: auto;
		display: flex;
		flex-direction: column;
		gap: var(--padding-small);
	}
	.heading {
		margin: var(--padding) 0 0;
		color: var(--text);
		font-weight: var(--font-weight-bold);
	}
	.heading:first-child {
		margin-top: 0;
	}
	.heading.dropped {
		color: var(--text-error);
	}
	.count {
		color: var(--text-weak);
		font-weight: var(--font-weight);
	}
	.row {
		display: flex;
		flex-direction: column;
		align-items: flex-start;
		gap: var(--padding-small);
		width: 100%;
		padding: var(--padding);
		border: none;
		border-radius: var(--border-radius);
		background: var(--background);
		color: var(--text);
		text-align: left;
		cursor: pointer;
		transition: background var(--transition-speed, 150ms);
	}
	.row.active {
		background: var(--background-indent);
	}
	.row:active {
		background: var(--background-active);
	}
	.chip {
		color: var(--this-text);
		font-weight: var(--font-weight-bold);
		max-width: 100%;
		overflow: hidden;
		text-overflow: ellipsis;
		white-space: nowrap;
	}
	.text {
		overflow-wrap: anywhere;
	}
	.empty,
	.hint {
		margin: 0;
		color: var(--text-weak);
	}
	.hint {
		font-size: 0.85em;
	}
</style>
