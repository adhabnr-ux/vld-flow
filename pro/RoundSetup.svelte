<script lang="ts">
	// VLD FLOW: start a round. Side is required (it drives ⌘P and the speech
	// checklist); the rest only labels the round in the notes and window title.
	import { onMount } from 'svelte';
	import { loadRound, type Side } from '$lib/models/ld';
	import { NATIVE } from '$lib/models/web';

	export let closePopup: () => void;

	const last = loadRound();
	let side: Side | null = null;
	let opponent = '';
	let judge = '';
	let round = '';
	let first: HTMLButtonElement;

	onMount(() => first?.focus());

	function start() {
		if (!side) return;
		(window as any).__vldStartRound?.({ side, opponent, judge, round });
		closePopup();
	}

	function keydown(e: KeyboardEvent) {
		if (e.key === 'Enter' && side) {
			e.preventDefault();
			start();
		}
	}
</script>

<!-- svelte-ignore a11y-no-static-element-interactions -->
<form class="top" on:submit|preventDefault={start} on:keydown={keydown}>
	<p class="lead">Your current flows stay in Saved flows{NATIVE ? ' and the Flow Archive' : ''}.</p>
	<div class="field">
		<span class="label" id="side-label">Your side</span>
		<div class="sides" role="radiogroup" aria-labelledby="side-label">
			<button
				type="button"
				bind:this={first}
				class="side palette-accent"
				class:on={side === 'aff'}
				role="radio"
				aria-checked={side === 'aff'}
				on:click={() => (side = 'aff')}>Aff</button
			>
			<button
				type="button"
				class="side palette-accent-secondary"
				class:on={side === 'neg'}
				role="radio"
				aria-checked={side === 'neg'}
				on:click={() => (side = 'neg')}>Neg</button
			>
		</div>
	</div>
	<label class="field">
		<span class="label">Opponent</span>
		<input bind:value={opponent} placeholder="name or school code" spellcheck="false" />
	</label>
	<label class="field">
		<span class="label">Judge</span>
		<input bind:value={judge} placeholder="optional" spellcheck="false" />
	</label>
	<label class="field">
		<span class="label">Round</span>
		<input bind:value={round} placeholder={last?.round ? `last: ${last.round}` : 'e.g. Round 3'} spellcheck="false" />
	</label>
	<button type="submit" class="start" disabled={!side}>
		{side ? `Start round as ${side === 'aff' ? 'Aff' : 'Neg'}` : 'Pick your side to start'}
	</button>
</form>

<style>
	.top {
		width: min(calc(100vw - var(--padding) * 4), 420px);
		padding: var(--padding-big);
		padding-top: calc(var(--button-size) + var(--padding) * 3);
		box-sizing: border-box;
		display: flex;
		flex-direction: column;
		gap: var(--padding-big);
		margin: 0;
	}
	.lead {
		margin: 0;
		color: var(--text-weak);
	}
	.field {
		display: flex;
		flex-direction: column;
		gap: var(--padding-small);
	}
	.label {
		color: var(--text);
		font-weight: var(--font-weight-bold);
	}
	.sides {
		display: grid;
		grid-template-columns: 1fr 1fr;
		gap: var(--padding);
	}
	.side {
		border: none;
		padding: var(--padding);
		border-radius: var(--border-radius);
		background: var(--background-indent);
		color: var(--this-text);
		font-weight: var(--font-weight-bold);
		cursor: pointer;
		transition: background var(--transition-speed, 150ms);
	}
	.side:hover {
		background: var(--this-background-indent);
	}
	.side.on {
		background: var(--this-background-active);
	}
	.side:focus-visible,
	.start:focus-visible,
	input:focus-visible {
		outline: 2px solid var(--color-accent);
		outline-offset: 1px;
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
		background: var(--background-active);
	}
	input::placeholder {
		color: var(--text-weak);
	}
	.start {
		border: none;
		padding: var(--padding);
		border-radius: var(--border-radius);
		background: var(--background-accent-active);
		color: var(--text-accent);
		font-weight: var(--font-weight-bold);
		cursor: pointer;
		transition: background var(--transition-speed, 150ms), transform 150ms;
	}
	.start:hover:not(:disabled) {
		background: var(--background-accent-indent);
	}
	.start:active:not(:disabled) {
		transform: scale(0.97);
	}
	.start:disabled {
		background: var(--background-indent);
		color: var(--text-weak);
		cursor: default;
	}
</style>
