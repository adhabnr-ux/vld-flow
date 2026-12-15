// VLD FLOW in a browser (Windows, Chromebook): the same app as the Mac build,
// minus the native shell. The Mac app's menu bar, chime and flow archive come
// from the shell, so in a browser the round tools live in the File popup, the
// shortcuts below stand in for the menus, and the timer chime uses Web Audio.

export const NATIVE =
	typeof window !== 'undefined' && !!(window as any).webkit?.messageHandlers?.flowerArchive;

const MAC = typeof navigator !== 'undefined' && /Mac|iPhone|iPad/.test(navigator.platform);
const MOD = MAC ? '⌘' : 'Ctrl+';
const ALT = MAC ? '⌥' : 'Alt+';

// Keys as the person sees them. Browsers keep Ctrl+T, Ctrl+N and Ctrl+1/2 for
// tabs and windows, so the web build moves those to Alt.
export const KEYS = NATIVE
	? { newRound: '⌘⇧N', timer: '⌘T', prep: '⌘P', checklist: '⌘L', unanswered: '⌘U', jump: '⌘K', next: '⌘]' }
	: {
			newRound: `${ALT}N`,
			timer: `${ALT}T`,
			prep: `${MOD}P`,
			checklist: `${MOD}L`,
			unanswered: `${MOD}U`,
			jump: `${MOD}K`,
			next: `${MOD}]`
		};

export const NEW_ROUND_PATH = NATIVE ? 'Round › New Round' : 'File › New round';
export const ARCHIVE_NOTE = NATIVE ? '; every flow is also kept in File › Show Flow Archive' : ' in this browser';

/** Timer alerts: the Mac shell plays its own chime, a browser plays this one. */
export function timerAlert(kind: 'done' | 'warn') {
	const shell = (window as any).webkit?.messageHandlers?.flowerTimer;
	if (shell) shell.postMessage(kind);
	else chime(kind);
}

let audio: AudioContext | null = null;
function chime(kind: 'done' | 'warn') {
	try {
		audio ??= new AudioContext();
		const notes = kind === 'done' ? [880, 660] : [660];
		notes.forEach((hz, i) => {
			const t = audio!.currentTime + i * 0.22;
			const osc = audio!.createOscillator();
			const gain = audio!.createGain();
			osc.frequency.value = hz;
			gain.gain.setValueAtTime(0.0001, t);
			gain.gain.exponentialRampToValueAtTime(0.25, t + 0.02);
			gain.gain.exponentialRampToValueAtTime(0.0001, t + 0.5);
			osc.connect(gain).connect(audio!.destination);
			osc.start(t);
			osc.stop(t + 0.5);
		});
	} catch {
		// no audio is fine; the timer still shows zero
	}
}

/** Menu shortcuts for the browser build. Call once the __vld hooks exist. */
export function installWebShortcuts() {
	if (NATIVE) return;
	// Browsers only allow sound after the person has interacted with the page.
	const unlock = () => {
		try {
			audio ??= new AudioContext();
			audio.resume();
		} catch {}
	};
	window.addEventListener('pointerdown', unlock, { once: true, capture: true });
	window.addEventListener('keydown', unlock, { once: true, capture: true });

	const w = window as any;
	window.addEventListener(
		'keydown',
		(e) => {
			const mod = MAC ? e.metaKey && !e.ctrlKey : e.ctrlKey && !e.metaKey;
			let run: (() => void) | null = null;
			if (mod && !e.altKey && !e.shiftKey) {
				if (e.code === 'KeyK') run = () => w.__flowerQuickSwitch?.();
				else if (e.code === 'KeyU') run = () => w.__vldUnanswered?.();
				else if (e.code === 'KeyL') run = () => w.__vldChecklist?.();
				else if (e.code === 'KeyP') run = () => w.__vldMyPrep?.();
				else if (e.code === 'BracketRight') run = () => w.__vldTimer?.('next');
			} else if (e.altKey && !e.ctrlKey && !e.metaKey && !e.shiftKey) {
				if (e.code === 'KeyT') run = () => w.__vldTimer?.('speech');
				else if (e.code === 'KeyN') run = () => w.__vldNewRound?.();
			}
			if (!run) return;
			e.preventDefault();
			e.stopPropagation();
			run();
		},
		{ capture: true }
	);
}
