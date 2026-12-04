// Schema validation and cross-reference checks for /data. Exit code 1 on any error.
import { readdirSync } from 'node:fs';
import { join } from 'node:path';
import { ROOT, readJson } from './load-content.mjs';

export function validateAll() {
  const errors = [];
  const err = (file, msg) => errors.push(`${file}: ${msg}`);
  const isInt = v => Number.isInteger(v);
  const req = (file, obj, path, spec) => {
    for (const [k, t] of Object.entries(spec)) {
      const v = obj[k];
      const where = `${path}.${k}`;
      if (v === undefined) { err(file, `${where} missing`); continue; }
      if (t === 'int') { if (!isInt(v)) err(file, `${where} must be an integer`); }
      else if (t === 'str') { if (typeof v !== 'string' || !v) err(file, `${where} must be a non-empty string`); }
      else if (t === 'bool') { if (typeof v !== 'boolean') err(file, `${where} must be boolean`); }
      else if (t === 'arr') { if (!Array.isArray(v)) err(file, `${where} must be an array`); }
      else if (t === 'obj') { if (!v || typeof v !== 'object' || Array.isArray(v)) err(file, `${where} must be an object`); }
      else if (t === 'keys') {
        if (!Array.isArray(v) || v.length < 2) { err(file, `${where} needs >= 2 keyframes`); continue; }
        let last = -Infinity;
        for (const kf of v) {
          if (!Array.isArray(kf) || kf.length !== 2 || !isInt(kf[0]) || !isInt(kf[1])) { err(file, `${where} keyframes must be [int, int]`); break; }
          if (kf[0] <= last) { err(file, `${where} keyframe x must ascend`); break; }
          last = kf[0];
        }
      } else if (t === 'range') {
        if (!Array.isArray(v) || v.length !== 2 || !isInt(v[0]) || !isInt(v[1]) || v[0] > v[1]) err(file, `${where} must be [min, max] integers`);
      }
    }
  };
  const noFloats = (file, v, path) => {
    if (typeof v === 'number' && !Number.isInteger(v)) err(file, `${path} is not an integer (the sim is integer-only)`);
    else if (Array.isArray(v)) v.forEach((x, i) => noFloats(file, x, `${path}[${i}]`));
    else if (v && typeof v === 'object') for (const k of Object.keys(v)) noFloats(file, v[k], `${path}.${k}`);
  };
  const unique = (file, list, what) => {
    const seen = new Set();
    for (const x of list) { if (seen.has(x.id)) err(file, `duplicate ${what} id ${x.id}`); seen.add(x.id); }
    return seen;
  };

  const manifest = readJson('data/manifest.json');
  const data = {};
  for (const f of [...manifest.files, ...manifest.nonSimFiles]) {
    try { data[f] = readJson('data/' + f); noFloats(f, data[f], '$'); } catch (e) { err(f, 'cannot parse: ' + e.message); }
  }
  if (errors.length) return errors;

  // sim.json
  const S = data['sim.json'];
  req('sim.json', S, '$', { simVersion: 'str', tickHz: 'int', speed: 'obj', gesture: 'obj', line: 'obj', pump: 'obj', timing: 'obj', link: 'obj', chain: 'obj', variety: 'obj', scoreFactors: 'obj', air: 'obj', tube: 'obj' });
  if (S.tickHz !== 60) err('sim.json', 'tickHz must be 60');
  req('sim.json', S.speed, '$.speed', { vMinMmps: 'int', vMaxMmps: 'int', startSpeed: 'int', relaxUpQ10: 'int', relaxDownQ10: 'int', targetByFoamDistanceMm: 'keys' });
  if (S.speed.vMinMmps >= S.speed.vMaxMmps) err('sim.json', 'vMinMmps must be below vMaxMmps');
  for (const g of ['perfect', 'good', 'ok', 'reach']) if (!isInt(S.timing.windowsMs[g])) err('sim.json', `timing.windowsMs.${g} missing`);
  for (const g of ['perfect', 'good', 'ok', 'off', 'free']) for (const t of ['scoreQ10', 'speedQ10']) if (!isInt(S.timing[t][g])) err('sim.json', `timing.${t}.${g} missing`);

  // section types
  const types = unique('section_types.json', data['section_types.json'].sectionTypes, 'section type');
  for (const t of data['section_types.json'].sectionTypes) req('section_types.json', t, t.id, { id: 'str', powerQ10: 'int', lipQ10: 'int', barrel: 'bool', final: 'bool' });

  // modifiers, moves
  const mods = unique('move_modifiers.json', data['move_modifiers.json'].modifiers, 'modifier');
  const moves = data['moves.json'].moves;
  const moveIds = unique('moves.json', moves, 'move');
  const families = new Set(moves.map(m => m.family));
  for (const m of moves) {
    const p = m.id;
    req('moves.json', m, p, { id: 'str', family: 'str', kind: 'str', status: 'str', unlock: 'obj', aimZone: 'str', priority: 'int', sections: 'arr', requiresSections: 'arr', offSectionAffinityQ10: 'int', loadRangeQ10: 'range', timingWindow: 'str', speedRequirement: 'int', speedCostQ8: 'int', speedReturnQ8: 'int', durationTicks: 'int', apexQ10: 'int', path: 'obj', modifiers: 'arr', link: 'obj', scoring: 'obj', cameraRef: 'str', effectRefs: 'arr', animationStatus: 'str' });
    if (!('animationRef' in m)) err('moves.json', `${p}.animationRef missing (use null when unimplemented)`);
    if (m.animationRef === null && m.animationStatus !== 'unimplemented') err('moves.json', `${p} has no animation but is not marked unimplemented`);
    if (!['high', 'mid', 'low'].includes(m.aimZone)) err('moves.json', `${p}.aimZone invalid`);
    if (!['turn', 'air', 'tube'].includes(m.kind)) err('moves.json', `${p}.kind invalid`);
    if (m.kind === 'air' && !m.air) err('moves.json', `${p} is kind air but has no air block`);
    if (m.path) req('moves.json', m.path, p + '.path', { apexH: 'int', apexAimH: 'int', exitH: 'int', line: 'keys', lineGradeBlend: 'bool' });
    if (m.apexQ10 < 1 || m.apexQ10 > 1024) err('moves.json', `${p}.apexQ10 out of range`);
    for (const s of [...(m.sections || []), ...(m.requiresSections || [])]) if (!types.has(s)) err('moves.json', `${p} references unknown section type ${s}`);
    for (const md of m.modifiers || []) if (!mods.has(md)) err('moves.json', `${p} references unknown modifier ${md}`);
  }
  for (const z of ['high', 'mid', 'low']) {
    if (!moves.some(m => m.aimZone === z && m.requiresSections.length === 0)) err('moves.json', `aim zone ${z} has no unconditional fallback move, so a release there could do nothing`);
  }

  // combos
  unique('combos.json', data['combos.json'].combos, 'combo');
  for (const cb of data['combos.json'].combos) {
    if (!isInt(cb.bonusMilli)) err('combos.json', `${cb.id}.bonusMilli missing`);
    if (!cb.sequenceFamilies && !cb.distinctMoves) err('combos.json', `${cb.id} needs sequenceFamilies or distinctMoves`);
    for (const f of cb.sequenceFamilies || []) if (!families.has(f)) err('combos.json', `${cb.id} references unknown family ${f}`);
  }

  // breaks
  const breakIds = unique('breaks.json', data['breaks.json'].breaks, 'break');
  for (const b of data['breaks.json'].breaks) {
    req('breaks.json', b, b.id, { id: 'str', name: 'str', status: 'str', forgiveness: 'obj', generator: 'obj' });
    const g = b.generator || {};
    req('breaks.json', g, b.id + '.generator', { heightMm: 'range', peelMmps: 'range', sectionCount: 'range', sectionLengthMm: 'range', barrelMm: 'range', closeoutPeelMmps: 'int', closeoutLengthMm: 'int', groupCorrelationQ10: 'int', typeWeights: 'obj' });
    for (const t of Object.keys(g.typeWeights || {})) if (!types.has(t)) err('breaks.json', `${b.id} weights unknown section type ${t}`);
  }

  // placeholder files must be explicit about their status
  for (const f of manifest.nonSimFiles) if (data[f].status !== 'awaiting_brief') err(f, 'placeholder file must carry status awaiting_brief until real content exists');

  // wave records
  const waveFiles = readdirSync(join(ROOT, 'data/waves'), { recursive: true }).map(String).filter(n => n.endsWith('.json')).sort();
  for (const f of waveFiles) {
    for (const e of validateWave(readJson('data/waves/' + f), types, breakIds, data['section_types.json'].sectionTypes)) err('waves/' + f, e);
  }
  return errors;
}

export function validateWave(w, types, breakIds, typeList) {
  const out = [];
  const isInt = v => Number.isInteger(v);
  for (const k of ['id', 'breakId', 'generatorVersion']) if (typeof w[k] !== 'string') out.push(`${k} missing`);
  for (const k of ['seed', 'heightMm', 'lengthMm', 'startSurferMm', 'startFoamMm']) if (!isInt(w[k])) out.push(`${k} must be an integer`);
  if (!breakIds.has(w.breakId)) out.push(`unknown break ${w.breakId}`);
  if (!Array.isArray(w.sections) || !w.sections.length) { out.push('no sections'); return out; }
  let cursor = 0;
  w.sections.forEach((s, i) => {
    if (!types.has(s.type)) out.push(`section ${i} unknown type ${s.type}`);
    if (s.startMm !== cursor) out.push(`section ${i} does not start where the previous one ends`);
    cursor = s.startMm + s.lengthMm;
    if (!(s.sweetMm > s.startMm && s.sweetMm < cursor)) out.push(`section ${i} sweet spot outside the section`);
    if (!isInt(s.peelMmps) || s.peelMmps <= 0) out.push(`section ${i} peelMmps invalid`);
    if (!Array.isArray(s.pace) || s.pace.length < 2) out.push(`section ${i} pace keyframes missing`);
    const t = typeList.find(x => x.id === s.type);
    if (t && t.barrel && !(s.barrelMm > 0)) out.push(`section ${i} is ${s.type} but has no barrel length`);
    if (t && !t.barrel && s.barrelMm !== 0) out.push(`section ${i} is ${s.type} but has a barrel length`);
    if (t && t.final && i !== w.sections.length - 1) out.push(`section ${i} is a final type but not last`);
  });
  if (cursor !== w.lengthMm) out.push('sections do not add up to lengthMm');
  const lt = typeList.find(x => x.id === w.sections[w.sections.length - 1].type);
  if (lt && !lt.final) out.push('last section must be an end closeout');
  return out;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const errors = validateAll();
  if (errors.length) { console.error(errors.join('\n')); console.error(`\n${errors.length} data error(s)`); process.exit(1); }
  console.log('data ok');
}
