// VLD FLOW: Lincoln-Douglas rules shared by the panels.
import type { BoxId, FlowId, Nodes } from './node';

export type Side = 'aff' | 'neg';

/** Speeches you write on the flow, in order (CX isn't flowed). */
export const LD_SPEECHES = ['AC', 'NC', '1AR', '2NR', '2AR'] as const;

/** Column names an LD flow can have. Older Flower LD sheets used "NR". */
const LD_COLUMNS = new Set(['AC', 'NC', '1AR', 'NR', '2NR', '2AR']);

export function speakerOf(speech: string): Side | null {
	if (speech === 'AC' || speech === '1AR' || speech === '2AR') return 'aff';
	if (speech === 'NC' || speech === 'NR' || speech === '2NR') return 'neg';
	return null;
}

/** True when every sheet is an LD sheet. VLD FLOW opens nothing else. */
export function isLDNodes(n: Nodes): boolean {
	return n.root.children.every((id) => {
		const flow = n[id];
		return !flow || flow.value.columns.every((c) => LD_COLUMNS.has(c));
	});
}

export const NOT_LD_MESSAGE =
	"This flow isn't Lincoln-Douglas (it was made for another format), so VLD FLOW won't open it.";

export type ArgItem = {
	flowId: FlowId;
	boxId: BoxId;
	sheet: string;
	madeIn: string;
	answerIn: string;
	side: Side;
	/** The next speech on this sheet already happened and skipped it. */
	dropped: boolean;
	text: string;
};

function hasContent(n: Nodes, id: BoxId): boolean {
	const v = n[id]?.value;
	return !!v && v.tag === 'box' && (v.isExtension === true || v.content.trim() !== '');
}

/** Every argument on the flow that has no response yet. Crossed-out ones are skipped. */
export function collectUnanswered(n: Nodes): ArgItem[] {
	const items: ArgItem[] = [];
	n.root.children.forEach((flowId, i) => {
		const flow = n[flowId];
		if (!flow) return;
		const cols = flow.value.columns;
		const sheet = flow.value.content.trim() || `${cols[0]} sheet ${i + 1}`;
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
			if (c >= cols.length - 1) continue; // the last speech: nothing answers it
			if ((box.children as BoxId[]).some((ch) => hasContent(n, ch))) continue;
			const fallback: Side = (c % 2 === 1) !== flow.value.invert ? 'neg' : 'aff';
			items.push({
				flowId,
				boxId: id,
				sheet,
				madeIn: cols[c],
				answerIn: cols[c + 1],
				side: speakerOf(cols[c]) ?? fallback,
				dropped: spoken.has(c + 1),
				text: v.content.trim()
			});
		}
	});
	return items;
}

/** CX questions worth asking in varsity LD, by the speech being questioned. */
export const CX_QUESTIONS: Record<'AC' | 'NC', string[]> = {
	AC: [
		'What is your standard, and why does it come first?',
		'Which contention links to the standard, and how?',
		'Are there spikes or a priori arguments? Where are they?',
		'What is your advocacy, and is it topical?',
		'If it is a K aff: what is the role of the ballot?',
		'Which arguments are you saying I can’t contest?'
	],
	NC: [
		'What is your standard, and how does it compare to mine?',
		'What is the status of the CP or the alt: conditional, dispositional?',
		'On T or theory: interp, violation, drop the debater or the argument, competing interps or reasonability, RVIs?',
		'Which offense links to which framework?',
		'What does the alt do, and what is the role of the ballot?',
		'Which perm do you say doesn’t work, and why?'
	]
};

export type RoundInfo = { side: Side; opponent: string; judge: string; round: string };

export function roundTitle(r: RoundInfo | null): string {
	if (!r) return 'VLD FLOW';
	const side = r.side === 'aff' ? 'Aff' : 'Neg';
	const vs = r.opponent.trim() ? ` vs ${r.opponent.trim()}` : '';
	const round = r.round.trim() ? `, ${r.round.trim()}` : '';
	return `${side}${vs}${round}`;
}

export function loadRound(): RoundInfo | null {
	try {
		const r = JSON.parse(localStorage.getItem('vld:round') ?? 'null');
		return r && (r.side === 'aff' || r.side === 'neg') ? r : null;
	} catch {
		return null;
	}
}

export function saveRound(r: RoundInfo) {
	localStorage.setItem('vld:round', JSON.stringify(r));
}

export function formatTime(ms: number): string {
	const total = Math.max(0, Math.ceil(ms / 1000));
	const m = Math.floor(total / 60);
	const s = total % 60;
	return `${m}:${s.toString().padStart(2, '0')}`;
}
