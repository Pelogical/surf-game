// Reads the touch traces in tests/traces (written by the app's debug overlay).
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { ROOT } from './load-content.mjs';
import { FreeInput } from '../prototype/app/input.js';

export const TRACE_DIR = join(ROOT, 'tests/traces');
export const traceNames = () => readdirSync(TRACE_DIR).filter(f => f.endsWith('.csv')).map(f => f.slice(0, -4)).sort();

// -> { rules, rides: [[row]] }. A ride starts wherever the tick count starts again.
export function loadTrace(name) {
  const lines = readFileSync(join(TRACE_DIR, name + '.csv'), 'utf8').trim().split('\n');
  const rules = (lines.find(l => l.startsWith('# rules ')) || '').slice(8);
  const [head, ...body] = lines.filter(l => !l.startsWith('#'));
  const cols = head.split(',');
  const num = v => (v === undefined || v === '' ? null : Number(v));
  const rides = [];
  let last = Infinity;
  for (const l of body) {
    const v = l.split(',');
    const get = k => v[cols.indexOf(k)];
    const row = { tick: Number(get('tick')), thumb: Number(get('thumb')), x: num(get('x')), y: num(get('y')), lx: num(get('lx')), ly: num(get('ly')),
      steer: Number(get('steer')), swipe: Number(get('swipe')), events: (get('events') || '').split(' ').filter(Boolean) };
    if (row.tick <= last) rides.push([]);
    last = row.tick;
    rides.at(-1).push(row);
  }
  return { rules, rides };
}

// The recorded touches as pointer calls on an input object, one sample per row. A recording that
// starts mid-ride is padded with untouched ticks so tick numbers line up.
export function replayTouches(ride, tuning, onSample) {
  const inp = new FreeInput(tuning);
  let down = false;
  for (let t = 1; t < ride[0].tick; t++) onSample(inp.sample(), null);
  for (const r of ride) {
    if (r.lx !== null && down) { inp.pointerMove(1, r.lx, r.ly); inp.pointerUp(1); down = false; }
    if (r.x !== null) { if (!down) { inp.pointerDown(1, r.x, r.y); down = true; } else inp.pointerMove(1, r.x, r.y); }
    else if (down) { inp.pointerUp(1); down = false; }
    onSample(inp.sample(), r);
  }
}
