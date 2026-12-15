<script context="module" lang="ts">
	// Ticks survive closing and reopening the checklist during a round.
	const ticked = new Set<string>();
</script>

<script lang="ts">
	// VLD FLOW: what to cover in one speech. For the chosen speech:
	//   Answer   their arguments that still need a response in this speech
	//   Extend   your arguments they dropped
	//   Watch    their arguments you dropped (they'll extend these)
	import { onDestroy, onMount } from 'svelte';
	import { nodes } from '$lib/models/store';
	import { KEYS } from '$lib/models/web';
	import { focusId, selectedFlowId } from '$lib/models/focus';
	import { collectUnanswered, formatTime, LD_SPEECHES, speakerOf, type ArgItem } from '$lib/models/ld';

	export let closePopup: () => void;

	type TimerInfo = { name?: string; index?: number; time?: number; running?: boolean };
	const readTimer = (): TimerInfo => (window as any).__vldSpeech ?? {};

	function startingSpeech(): string {
		const name = readTimer().name ?? 'AC';
		if ((LD_SPEECHES as readonly string[]).includes(name)) return name;
		// During CX, plan the speech that comes next.
		return name === 'CX' && readTimer().time !== undefined ? nextAfterCX() : 'AC';
	}
	function nextAfterCX(): string {
		const order = ['AC', 'CX', 'NC', 'CX', '1AR', '2NR', '2AR'];
		const i = readTimer().index ?? 1;
		return order.slice(i + 1).find((s) => s !== 'CX') ?? '1AR';
	}

	let speech = startingSpeech();
	let timer: TimerInfo = readTimer();
	let version = 0;
	const poll = setInterval(() => (timer = readTimer()), 200);
	onDestroy(() => clearInterval(poll));

	let top: HTMLDivElement;
	onMount(() => top?.focus());

	$: speaker = speakerOf(speech);
	$: items = collectUnanswered($nodes);
	$: answer = items.filter((i) => i.answerIn === speech);
	$: extend = items.filter((i) => i.side === speaker && i.dropped && i.answerIn !== speech);
	$: watch = items.filter((i) => i.side !== speaker && i.dropped && i.answerIn !== speech);
	$: sections = [
		{ key: 'answer', title: `Answer in your ${speech}`, empty: speech === 'AC' ? 'Nothing to answer: the AC comes first.' : 'Everything has an answer.', items: answer },
		{ key: 'extend', title: 'Extend: they dropped these', empty: 'They haven’t dropped anything of yours yet.', items: extend },
		{ key: 'watch', title: 'Watch: you dropped these', empty: 'You haven’t dropped anything.', items: watch }
	];

	const keyOf = (it: ArgItem) => `${speech}:${it.boxId}`;
	function toggle(it: ArgItem) {
		const k = keyOf(it);
		if (ticked.has(k)) ticked.delete(k);
		else ticked.add(k);
		version++;
	}
	$: done = (version, (it: ArgItem) => ticked.has(keyOf(it)));
	$: remaining = (version, answer.filter((it) => !ticked.has(keyOf(it))).length);

	function go(it: ArgItem) {
		closePopup();
		$focusId = null;
		$selectedFlowId = it.flowId;
		$focusId = it.boxId;
	}
</script>

<!-- svelte-ignore a11y-no-noninteractive-tabindex -->
<div class="top" bind:this={top} tabindex="0">
	<div class="head">
		<div class="speeches" role="tablist" aria-label="Speech">
			{#each LD_SPEECHES as s}
				<button
					class="speech"
					class:palette-accent={speakerOf(s) === 'aff'}
					class:palette-accent-secondary={speakerOf(s) === 'neg'}
					class:on={speech === s}
					role="tab"
					aria-selected={speech === s}
					on:click={() => (speech = s)}>{s}</button
				>
			{/each}
		</div>
		<div
			class="clock"
			class:running={timer.running}
			class:palette-accent={speakerOf(timer.name ?? '') === 'aff'}
			class:palette-accent-secondary={speakerOf(timer.name ?? '') === 'neg'}
		>
			<span class="time">{timer.time !== undefined ? formatTime(timer.time) : '–:––'}</span>
			<span class="which">{timer.name ? `${timer.name} timer${timer.running ? '' : ', paused'}` : 'timer'} · {KEYS.timer}</span>
		</div>
	</div>
	<p class="summary">
		{speech} is the {speaker === 'aff' ? 'aff' : 'neg'}’s speech.
		{#if answer.length}{remaining} of {answer.length} still to answer.{/if}
	</p>
	<div class="sections">
		{#each sections as sec (sec.key)}
			<section class={sec.key}>
				<h2>{sec.title} <span class="count">{sec.items.length}</span></h2>
				{#each sec.items as it (it.boxId)}
					<div class="row" class:ticked={done(it)}>
						<input
							type="checkbox"
							checked={done(it)}
							on:change={() => toggle(it)}
							aria-label={`Mark covered: ${it.text}`}
						/>
						<button class="body" on:click={() => go(it)} title="Jump to it on the flow">
							<span class="chip" class:palette-accent={it.side === 'aff'} class:palette-accent-secondary={it.side === 'neg'}
								>{it.madeIn} · {it.sheet}</span
							>
							<span class="text">{it.text.length > 140 ? it.text.slice(0, 140) + '…' : it.text}</span>
						</button>
					</div>
				{:else}
					<p class="empty">{sec.empty}</p>
				{/each}
			</section>
		{/each}
	</div>
	<p class="hint">Tick things off as you go. Click an argument to jump to it. Esc closes; ticks are kept.</p>
</div>

<style>
	.top {
		width: min(calc(100vw - var(--padding) * 4), 640px);
		padding: var(--padding-big);
		padding-top: calc(var(--button-size) + var(--padding) * 3);
		box-sizing: border-box;
		display: flex;
		flex-direction: column;
		gap: var(--padding);
		outline: none;
	}
	.head {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: var(--padding-big);
		flex-wrap: wrap;
	}
	.speeches {
		display: flex;
		gap: var(--padding-small);
		padding: var(--padding-small);
		background: var(--background-indent);
		border-radius: var(--border-radius);
	}
	.speech {
		border: none;
		background: none;
		color: var(--this-text);
		padding: var(--padding-small) var(--padding);
		border-radius: var(--border-radius-small);
		cursor: pointer;
		transition: background var(--transition-speed, 150ms);
	}
	.speech:hover {
		background: var(--this-background-indent);
	}
	.speech.on {
		background: var(--this-background-active);
		font-weight: var(--font-weight-bold);
	}
	.clock {
		display: flex;
		flex-direction: column;
		align-items: flex-end;
		color: var(--this-text);
	}
	.time {
		font-size: 2.4em;
		line-height: 1.1;
		font-weight: var(--font-weight-bold);
		font-variant-numeric: tabular-nums;
	}
	.which {
		color: var(--text-weak);
		font-size: 0.85em;
	}
	.summary {
		margin: 0;
		color: var(--text-weak);
	}
	.sections {
		max-height: min(52vh, 480px);
		overflow-y: auto;
		display: flex;
		flex-direction: column;
		gap: var(--padding-big);
	}
	section {
		display: flex;
		flex-direction: column;
		gap: var(--padding-small);
	}
	h2 {
		font-size: 1em;
		font-weight: var(--font-weight-bold);
		margin: 0;
		color: var(--text);
	}
	.watch h2 {
		color: var(--text-error);
	}
	.count {
		color: var(--text-weak);
		font-weight: var(--font-weight);
	}
	.row {
		display: flex;
		align-items: flex-start;
		gap: var(--padding);
		padding: var(--padding-small) var(--padding);
		border-radius: var(--border-radius);
		transition: background var(--transition-speed, 150ms);
	}
	.row:hover {
		background: var(--background-indent);
	}
	.row input {
		margin-top: 0.3em;
		accent-color: var(--color-accent);
		cursor: pointer;
	}
	.row.ticked .text {
		text-decoration: line-through;
		color: var(--text-weak);
	}
	.body {
		display: flex;
		flex-direction: column;
		align-items: flex-start;
		gap: 2px;
		border: none;
		background: none;
		padding: 0;
		color: var(--text);
		text-align: left;
		cursor: pointer;
		min-width: 0;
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
