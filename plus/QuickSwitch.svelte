<script lang="ts">
	// Flower Plus: jump to any flow, or to any box, by typing part of its text.
	import { onMount, tick } from 'svelte';
	import { nodes } from '$lib/models/store';
	import { focusId, lastFocusIds, selectedFlowId } from '$lib/models/focus';
	import type { BoxId, FlowId, Nodes } from '$lib/models/node';

	export let closePopup: () => void;

	type Result = {
		flowId: FlowId;
		target: FlowId | BoxId;
		flowName: string;
		invert: boolean;
		column: string | null;
		before: string;
		match: string;
		after: string;
	};

	const MAX_BOX_RESULTS = 40;
	let query = '';
	let input: HTMLInputElement;
	let list: HTMLDivElement;
	let active = 0;

	onMount(() => input?.focus());

	function nameOf(n: Nodes, id: FlowId, i: number): string {
		return n[id]?.value.content.trim() || `untitled flow ${i + 1}`;
	}

	function split(text: string, needle: string) {
		const at = text.toLowerCase().indexOf(needle);
		const start = Math.max(0, at - 28);
		const end = Math.min(text.length, at + needle.length + 40);
		return {
			before: (start > 0 ? '…' : '') + text.slice(start, at),
			match: text.slice(at, at + needle.length),
			after: text.slice(at + needle.length, end) + (end < text.length ? '…' : '')
		};
	}

	function search(n: Nodes, q: string): Result[] {
		const needle = q.trim().toLowerCase();
		const out: Result[] = [];
		n.root.children.forEach((flowId, i) => {
			const flow = n[flowId];
			if (!flow) return;
			const name = nameOf(n, flowId, i);
			if (!needle || name.toLowerCase().includes(needle)) {
				out.push({
					flowId,
					target: flowId,
					flowName: name,
					invert: flow.value.invert,
					column: null,
					...(needle ? split(name, needle) : { before: name, match: '', after: '' })
				});
			}
		});
		if (!needle) return out;
		let boxes = 0;
		n.root.children.forEach((flowId, i) => {
			const flow = n[flowId];
			if (!flow) return;
			const stack: BoxId[] = [...(flow.children as BoxId[])].reverse();
			while (stack.length && boxes < MAX_BOX_RESULTS) {
				const id = stack.pop() as BoxId;
				const box = n[id];
				if (!box || box.value.tag !== 'box') continue;
				if (box.value.content.toLowerCase().includes(needle)) {
					boxes++;
					out.push({
						flowId,
						target: id,
						flowName: nameOf(n, flowId, i),
						invert: flow.value.invert,
						column: flow.value.columns[box.level - 1] ?? null,
						...split(box.value.content, needle)
					});
				}
				for (const child of [...(box.children as BoxId[])].reverse()) stack.push(child);
			}
		});
		return out;
	}

	$: results = search($nodes, query);
	$: query, (active = 0);

	// Same steps as clicking a tab in the sidebar (clickTab in routes/app).
	function go(r: Result) {
		closePopup();
		$focusId = null;
		$selectedFlowId = r.flowId;
		$focusId = r.target === r.flowId ? $lastFocusIds[r.flowId] ?? r.flowId : r.target;
	}

	async function keydown(e: KeyboardEvent) {
		if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
			e.preventDefault();
			if (!results.length) return;
			const step = e.key === 'ArrowDown' ? 1 : -1;
			active = (active + step + results.length) % results.length;
			await tick();
			list?.querySelector('.active')?.scrollIntoView({ block: 'nearest' });
		} else if (e.key === 'Enter') {
			e.preventDefault();
			if (results[active]) go(results[active]);
		}
	}
</script>

<div class="top">
	<input
		bind:this={input}
		bind:value={query}
		on:keydown={keydown}
		placeholder="flow name or anything you flowed"
		spellcheck="false"
		aria-label="Search flows"
	/>
	<div class="results" bind:this={list} role="listbox">
		{#each results as r, i (r.target)}
			<button
				class="row"
				class:active={i === active}
				role="option"
				aria-selected={i === active}
				on:mousemove={() => (active = i)}
				on:click={() => go(r)}
			>
				<span class="chip" class:palette-accent={!r.invert} class:palette-accent-secondary={r.invert}
					>{r.column ? `${r.flowName} › ${r.column}` : r.flowName}</span
				>
				{#if r.target !== r.flowId}
					<span class="text">{r.before}<mark>{r.match}</mark>{r.after}</span>
				{/if}
			</button>
		{:else}
			<p class="empty">
				{#if $nodes.root.children.length === 0}
					No flows yet. Start one with the aff or neg button.
				{:else}
					Nothing matches “{query.trim()}”.
				{/if}
			</p>
		{/each}
	</div>
	<p class="hint">↑ ↓ to choose, Enter to jump, Esc to close</p>
</div>

<style>
	.top {
		width: min(calc(100vw - var(--padding) * 4), 560px);
		padding: var(--padding-big);
		padding-top: calc(var(--button-size) + var(--padding) * 3);
		box-sizing: border-box;
		display: flex;
		flex-direction: column;
		gap: var(--padding);
	}
	input {
		width: 100%;
		padding: var(--padding);
		box-sizing: border-box;
		background: var(--background-indent);
		border: none;
		border-radius: var(--border-radius);
		color: var(--text);
	}
	input:focus {
		outline: none;
		background: var(--background-active);
	}
	input::placeholder {
		color: var(--text-weak);
	}
	.results {
		max-height: min(50vh, 420px);
		overflow-y: auto;
		display: flex;
		flex-direction: column;
		gap: var(--padding-small);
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
		color: var(--text);
		overflow-wrap: anywhere;
	}
	mark {
		background: var(--background-accent-active);
		color: inherit;
		border-radius: var(--border-radius-small);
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
