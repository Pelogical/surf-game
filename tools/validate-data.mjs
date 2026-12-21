// Schema validation and cross-reference checks for /data. Exit code 1 on any error.
import { readdirSync, existsSync } from 'node:fs';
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
    if (!Number.isInteger(g.hollowMinHeightMm) || g.hollowMinHeightMm < 0) err('breaks.json', `${b.id}.generator.hollowMinHeightMm must be a non-negative integer`);
    if ((g.typeWeights || {}).hollow > 0 && !(g.barrelMm && g.barrelMm[0] > 0)) err('breaks.json', `${b.id} can throw hollow sections but has no barrel length`);
  }

  // placeholder files must be explicit about their status
  for (const f of manifest.nonSimFiles) if (data[f].status !== 'awaiting_brief') err(f, 'placeholder file must carry status awaiting_brief until real content exists');

  // free-carve rules and touch tuning (kept out of the manifest: it is not part of the older sim's data hash)
  try { for (const e of validateFree(readJson('data/free.json'))) err('free.json', e); }
  catch (e) { err('free.json', 'cannot parse: ' + e.message); }

  // player progression: read by the app only (levels, stat ranks, ride rewards, starter boards)
  try { for (const e of validateProgression(readJson('data/progression.json'), readJson('art/boards/index.json'))) err('progression.json', e); }
  catch (e) { err('progression.json', 'cannot parse: ' + e.message); }
  try { for (const e of validatePacks(readJson('data/packs.json'), readJson('art/boards/index.json'))) err('packs.json', e); }
  catch (e) { err('packs.json', 'cannot parse: ' + e.message); }
  try { for (const e of validateCollection(readJson('data/collection.json'), readJson('art/boards/index.json'))) err('collection.json', e); }
  catch (e) { err('collection.json', 'cannot parse: ' + e.message); }
  try { for (const e of validateStore(readJson('data/store.json'))) err('store.json', e); }
  catch (e) { err('store.json', 'cannot parse: ' + e.message); }
  try { for (const e of validateStyleUnlocks(readJson('data/riding_styles.json'))) err('riding_styles.json', e); }
  catch (e) { err('riding_styles.json', 'cannot parse: ' + e.message); }
  // product_scope.json (owner 2026-12-11): what the player sees; breaks it names must exist.
  try { for (const e of validateProductScope(readJson('data/product_scope.json'), readJson('data/breaks.json'), readJson('data/campaign.json'))) err('product_scope.json', e); }
  catch (e) { err('product_scope.json', e.message); }
  try { for (const e of validateMonetization(readJson('data/monetization.json'))) err('monetization.json', e); }
  catch (e) { err('monetization.json', 'cannot parse: ' + e.message); }
  // arcade.json (owner 2026-12-20, arcade direction): the run's timer, combo, goals and board unlocks (SurfFrontEnd Arcade.swift).
  try { for (const e of validateArcade(readJson('data/arcade.json'), readJson('data/board_classes.json'), readJson('data/free.json'))) err('arcade.json', e); }
  catch (e) { err('arcade.json', 'cannot parse: ' + e.message); }
  try {
    const C = readJson('data/campaign.json'), P = readJson('data/progression.json'), K = readJson('data/contests.json');
    if (!(C.perfectScoreMilli > 0)) err('campaign.json', 'perfectScoreMilli must be positive');
    if (!(C.clearPlace >= 1)) err('campaign.json', 'clearPlace must be at least 1');
    if (!C.breaks.length || C.breaks[0].level !== 1) err('campaign.json', 'the first break must open at level 1');
    const tiers = new Set(C.tiers.map(t => t.tier)), regions = new Set(C.regions.map(r => r.id));
    C.breaks.forEach((b, i) => {
      if (i && b.level < C.breaks[i - 1].level) err('campaign.json', `${b.id}: levels must not fall`);
      if (i && b.tier < C.breaks[i - 1].tier) err('campaign.json', `${b.id}: tiers must not fall`);
      if (b.level > P.levelCap) err('campaign.json', `${b.id}: level ${b.level} is above the level cap`);
      if (!tiers.has(b.tier)) err('campaign.json', `${b.id}: unknown tier ${b.tier}`);
      if (!regions.has(b.region)) err('campaign.json', `${b.id}: unknown region ${b.region}`);
      for (const cls of b.contestBoards || []) if (!(P.boardClasses || []).includes(cls)) err('campaign.json', `${b.id}: unknown contest board ${cls}`);
      const n = (K.challenges.breaks[b.id] || []).length;
      if (n !== K.challenges.perBreakByTier[b.tier - 1]) err('contests.json', `${b.id}: needs ${K.challenges.perBreakByTier[b.tier - 1]} challenges, has ${n}`);
      if (!K.formats.some(f => f.tier === b.tier)) err('contests.json', `no heat format for tier ${b.tier}`);
      const field = K.rivals.filter(r => r.tiers[0] <= b.tier && b.tier <= r.tiers[1]).length;
      const need = (K.formats.find(f => f.tier === b.tier) || {}).rivals || 3;
      if (field < need) err('contests.json', `tier ${b.tier}: ${field} rivals for a field of ${need}`);
    });
    for (const t of C.tiers) if (t.opensAfterTier && !(t.clearsNeeded >= 1 && t.clearsNeeded <= C.breaks.filter(b => b.tier === t.opensAfterTier).length)) err('campaign.json', `tier ${t.tier}: clearsNeeded out of range`);
    if (C.breaks.at(-1).level !== 25) err('campaign.json', 'owner: the biggest break unlocks at level 25');
    // Career must not dead-end in this build: each tier's opening needs that many playable clears in the tier before.
    for (const t of C.tiers) if (t.opensAfterTier && C.breaks.some(b => b.tier === t.tier && b.playable)
      && C.breaks.filter(b => b.tier === t.opensAfterTier && b.playable).length < t.clearsNeeded)
      err('campaign.json', `tier ${t.tier}: needs ${t.clearsNeeded} clears in tier ${t.opensAfterTier} but fewer stops there are playable`);
    for (const b of C.breaks) if (b.venue && !C.breaks.some(v => v.id === b.venue)) err('campaign.json', `${b.id}: unknown venue ${b.venue}`);
    if (!(K.judging.panel >= 3) || K.judging.countingWaves !== 2) err('contests.json', 'judging: a panel of 3+ and best-two scoring');
    const allIds = Object.values(K.challenges.breaks).flat().map(c => c.id);
    if (new Set(allIds).size !== allIds.length) err('contests.json', 'challenge ids must be unique');
  } catch (e) { err('campaign.json', 'cannot parse: ' + e.message); }

  // haptics and camera: presentation only, bundled by the app
  try { for (const e of validatePresentation(readJson('data/presentation.json'))) err('presentation.json', e); }
  catch (e) { err('presentation.json', 'cannot parse: ' + e.message); }

  // the lineup: which Newport waves come through, and the paddling numbers
  try { for (const e of validateLineup(readJson('data/lineup.json'), (f) => existsSync(join(ROOT, 'data/waves', f)) || existsSync(join(ROOT, 'data/waves/generated', f)))) err('lineup.json', e); }
  catch (e) { err('lineup.json', 'cannot parse: ' + e.message); }

  // wave records
  const waveFiles = readdirSync(join(ROOT, 'data/waves'), { recursive: true }).map(String).filter(n => n.endsWith('.json')).sort();
  for (const f of waveFiles) {
    for (const e of validateWave(readJson('data/waves/' + f), types, breakIds, data['section_types.json'].sectionTypes)) err('waves/' + f, e);
  }
  // wave_catching.json (not part of the ride-sim manifest; read by the native session/takeoff layer)
  if (existsSync(join(ROOT, 'data/wave_catching.json'))) {
    const F = 'wave_catching.json';
    let C; try { C = readJson('data/wave_catching.json'); noFloats(F, C, '$'); } catch (e) { err(F, 'cannot parse: ' + e.message); }
    if (C) {
      req(F, C, '$', { version: 'int', tickHz: 'int', arrival: 'obj', generator: 'obj', paddle: 'obj', catch: 'obj', stoke: 'obj', session: 'obj', camera: 'obj', cues: 'obj' });
      if (C.tickHz !== 60) err(F, 'tickHz must be 60');
      req(F, C.arrival, '$.arrival', { visibleMs: 'int', readyWindowMs: 'range', setGapPermille: 'int', passMs: 'int' });
      for (const k of ['point', 'reef', 'beach']) {
        const g = C.generator[k]; if (!g) { err(F, `generator.${k} missing`); continue; }
        req(F, g, `$.generator.${k}`, { sizePermille: 'range', setSizePermille: 'int', steepPermille: 'range', reachPermille: 'range', taperPermille: 'range', peelPermille: 'range', rideMs: 'range', closeoutPermille: 'int', setEvery: 'range' });
        if (!Array.isArray(C.arrival.gapMs?.[k])) err(F, `arrival.gapMs.${k} missing`);
      }
      req(F, C.paddle, '$.paddle', { strokeGainPermille: 'int', dragPermillePerSec: 'int', vmaxPermille: 'int', turnToShoreMs: 'int', strokeAnimMs: 'int' });
      req(F, C.catch, '$.catch', { faceMs: 'int', assistPermille: 'int', catchAtPermille: 'int', pickupPermille: 'int', pickupPowerExpPermille: 'int', earlyHoldGraceMs: 'int', holdToPopMs: 'int', lateMs: 'int', hollowFallsAtPermille: 'int', popAnimMs: 'int' });
      req(F, C.stoke, '$.stoke', { strokePermillePerRank: 'int', vmaxPermillePerRank: 'int', assistPermillePerRank: 'int', latePermillePerRank: 'int', recoverPermillePerRank: 'int' });
      if (C.catch.pickupPermille >= C.catch.catchAtPermille) err(F, 'catch.pickupPermille must be below catchAtPermille');
      const fr = C.session?.free; if (!fr || !Array.isArray(fr.streakMultPermille) || fr.streakMultPermille[0] !== 1000) err(F, 'session.free.streakMultPermille must start at 1000');
      else if (fr.streakMultPermille.some((v, i, a) => i && v <= a[i - 1])) err(F, 'session.free.streakMultPermille must ascend');
      for (const k of ['A', 'B', 'C']) if (!C.camera[k]) err(F, `camera.${k} missing`);
    }
  }
  return errors;
}

// Shape of data/free.json: every number the rules, the input classes and the Swift port read, plus the
// relations between them that the rules assume. Returns messages; empty means it passed.
export function validateFree(F) {
  const out = [];
  const isInt = v => Number.isInteger(v);
  const obj = v => v && typeof v === 'object' && !Array.isArray(v);
  const ints = (where, v, n) => { if (!Array.isArray(v) || (n && v.length !== n) || !v.every(isInt)) out.push(`${where} must be ${n || 'a list of'} integers`); };
  const keys = (where, v) => {
    if (!Array.isArray(v) || v.length < 2 || !v.every(k => Array.isArray(k) && k.length === 2 && k.every(isInt))) return out.push(`${where} needs >= 2 [int, int] keyframes`);
    if (v.some((k, i) => i && k[0] <= v[i - 1][0])) out.push(`${where} keyframe x must ascend`);
  };
  const need = (where, o, names) => {
    if (!obj(o)) return out.push(`${where} must be an object`);
    for (const k of names.split(' ')) if (!isInt(o[k])) out.push(`${where}.${k} must be an integer`);
  };
  if (!obj(F)) return ['not an object'];
  const floats = (v, path) => {
    if (typeof v === 'number' && !isInt(v)) out.push(`${path} is not an integer (the rules are integer-only)`);
    else if (v && typeof v === 'object') for (const k of Object.keys(v)) floats(v[k], `${path}.${k}`);
  };
  floats(F, '$');
  if (typeof F.rulesVersion !== 'string' || !/^free-\d+\.\d+\.\d+$/.test(F.rulesVersion)) out.push('$.rulesVersion must look like free-0.0.0');
  need('$', F, 'faceLenQ10 startMmps vCapMmps turnRate centerRate centerWithin gravityFaceMmps2 climbGravityQ10 climbDragQ10 dragK flatsDragQ10 flatsTurnBack handDragQ10 lipFallQ10 carryFadeMmpsPerTick rearmBelowHQ10 unarmedQ10 repeatQ10 foamGraceMm cutbackMinHQ10');
  const blocks = {
    pump: 'gainMmps quickTicks slowQ10 capMmps', tube: 'maxHQ10 sweetHQ10 sweetAtMm sweetRiseHQ10PerM sweetMinHQ10 sweetMaxHQ10 bandHalfStartHQ10 bandHalfMinHQ10 bandNarrowMs hardMarginHQ10 graceMs driftHQ10PerS steerQ10 foamBallMm potMilliPerSecond graceQ10 paceRelaxQ10 exitDriftMmps lineDriveMmpsPerHQ10 pullInMm pullInMmps pullInMs pullInDepthQ10 pullInGainQ10', surfer: 'skill speed style',
    stats: 'pushQ10PerSpeed pumpQ10PerSpeed peakFullHPerStyle lipFallPerStyle distanceQ10PerSkill', assist: 'nearMm farMm farDecelMmps2PerM nearAccelMmps2PerM pumpingFarQ10',
    slot: 'hQ10 returnTicks returnTurnRate returnGainQ10 returnMaxAng softTopHQ10 softTopLimitHQ10 softTopTurnRate', steer: 'maxAng gainQ10', charge: 'perUnitMmps wideCap maxHQ10',
    flow: 'minSwing minSteerSwing minTicks windowTicks warmupReversals linkBonusQ10 maxLinks',
    input: 'rangePt expoMilli flickPt flickTicks flickAxisMilli flickCooldownTicks leftWaitTicks holdSteer recentreMilli',
    floater: 'code enterHQ10 minPush minAng minMmps dwellTicks rideTicks dropTicks riseTicks rideHQ10 dropAng dragQ10 endSteer baseMilli',
    release: 'holdTicks returnAboveHQ10', autoAir: 'minHQ10 minPush minMmps', combo: 'bufferTicks keepTicks', limit: 'aheadMm',
    air: 'minHQ10 flickFromHQ10 flickWaitTicks minAng vzQ10 minVzMmps gravityMmps2 landSpeedQ10',
  };
  for (const [k, names] of Object.entries(blocks)) need('$.' + k, F[k], names);
  // Founder playtest 2026-12-10 (optional, game rules only): the brake and the assisted top turn.
  if (F.stall) need('$.stall', F.stall, 'minLeadMm softMm dragMmps2 pushCutQ10 riseRate fallRate');
  if (F.ridingZone) need('$.ridingZone', F.ridingZone, 'pumpAheadMm pumpBankQ10 farFromLeadMm farDecelMmps2PerM powerMomQ10');
  if (F.barrelAssist) need('$.barrelAssist', F.barrelAssist, 'trimGainQ10 trimMaxHQ10PerS steerFull bandHalfStartHQ10 bandHalfMinHQ10 graceMs settleTicks pullInDepthQ10 exitDriftMmps brakeMmps lineOutMmpsPerHQ10 lineInMmpsPerHQ10 deepMarginMm deepSoftMm deepOverMm roofSteer roofEaseHQ10PerS takeoffTicks');
  if (F.assistedTurn) need('$.assistedTurn', F.assistedTurn, 'apexHQ10 setupMaxTicks setupMinClimbHQ10 autoFromHQ10 reverseSteer reverseDecay powerSpeedLoMmps powerSpeedHiMmps powerSpeedQ10 powerSteepQ10 powerReachQ10');
  if (F.assistedTurn && F.assistedTurn.apexHQ10 > 1024) out.push('$.assistedTurn.apexHQ10 must not pass the drawn lip (1024)');
  if (F.input && (F.input.brakeDeadPt !== undefined || F.input.brakeRangePt !== undefined)) need('$.input', F.input, 'brakeDeadPt brakeRangePt');
  if (out.length) return out;                      // the relations below need the shape to be right

  if (typeof F.pump.enabled !== 'boolean') out.push('$.pump.enabled must be boolean');
  keys('$.pushByFoamDistanceMm', F.pushByFoamDistanceMm);
  keys('$.scoreByPeakH', F.scoreByPeakH);
  keys('$.air.scoreByLaunchH', F.air.scoreByLaunchH);
  keys('$.flow.gainBySwing', F.flow.gainBySwing);
  keys('$.tube.sizeQ10ByWaveMm', F.tube.sizeQ10ByWaveMm);
  { // the barrel's band must sit on the face and under the lip hit, at every sweet spot the rules can pick
    const T = F.tube;
    if (T.sweetMinHQ10 > T.sweetMaxHQ10) out.push('$.tube.sweetMinHQ10 is above sweetMaxHQ10');
    if (T.bandHalfMinHQ10 > T.bandHalfStartHQ10 || T.bandHalfMinHQ10 <= 0) out.push('$.tube band must narrow from bandHalfStartHQ10 to a positive bandHalfMinHQ10');
    if (T.sweetMaxHQ10 + T.bandHalfStartHQ10 >= T.maxHQ10) out.push('$.tube.maxHQ10 must stay above the top of the widest band');
    if (T.sweetMinHQ10 - T.bandHalfStartHQ10 - T.hardMarginHQ10 < 0) out.push('$.tube low limit must stay on the face');
  }
  ints('$.tierSpeedMmps', F.tierSpeedMmps, 3);
  for (const k of ['tierVzBonusMmps', 'spins', 'baseMilli']) ints('$.air.' + k, F.air[k], 3);
  if (!Array.isArray(F.air.names) || F.air.names.length !== 3) out.push('$.air.names must name 3 tiers');
  for (const k of ['turn', 'cutback', 'carve']) {
    const t = obj(F.tricks) && F.tricks[k];
    need('$.tricks.' + k, t, 'code target dir');
    if (!t) continue;
    for (const a of ['ticks', 'speedKeepQ10', 'baseMilli', ...(t.tight ? [] : ['regather', 'boost'])]) ints(`$.tricks.${k}.${a}`, t[a], 3);
    if (!Array.isArray(t.names) || t.names.length !== 3) out.push(`$.tricks.${k}.names must name 3 tiers`);
    for (const b of ['relative', 'peakScored', 'tight']) if (typeof t[b] !== 'boolean') out.push(`$.tricks.${k}.${b} must be boolean`);
    if (t.extend) { need(`$.tricks.${k}.extend`, t.extend, 'target bonusQ10 decideQ10 driveAng'); for (const a of ['ticks', 'regather', 'boost']) ints(`$.tricks.${k}.extend.${a}`, t.extend[a], 3); }
  }
  need('$.animations', F.animations, 'endDropQ10 boostMs takeoverSteer driveTurnRate keepLineWithin');
  const anims = (obj(F.animations) && Array.isArray(F.animations.turn)) ? F.animations.turn : [];
  if (!anims.length) out.push('$.animations.turn must list animations');
  for (const a of anims) {
    need(`$.animations.turn.${a.id}`, a, 'durationMs regatherMs boostMmps distanceMm reachMm apexQ10 minWaveHeightMm baseMilli speedKeepQ10');
    if (typeof a.id !== 'string' || typeof a.name !== 'string') out.push('$.animations.turn entries need an id and a name');
  }
  if ((F.loadout?.turn || []).length !== 3) out.push('$.loadout.turn must pick 3 animations');
  for (const id of F.loadout?.turn || []) if (!anims.some(a => a.id === id)) out.push(`$.loadout.turn names unknown animation ${id}`);

  const less = (a, b, what) => { if (!(a < b)) out.push(what); };
  const atMost = (a, b, what) => { if (!(a <= b)) out.push(what); };
  less(0, F.startMmps, 'startMmps must be positive');
  less(F.startMmps, F.vCapMmps, 'startMmps must be below vCapMmps');
  if (F.tierSpeedMmps[0] !== 0 || !(F.tierSpeedMmps[1] < F.tierSpeedMmps[2])) out.push('tierSpeedMmps must start at 0 and ascend');
  atMost(F.air.flickFromHQ10, F.air.minHQ10, 'air.flickFromHQ10 must not be above air.minHQ10');
  less(F.air.minHQ10, F.lipFallQ10, 'air.minHQ10 must be below lipFallQ10');
  less(F.slot.softTopHQ10, F.slot.softTopLimitHQ10, 'slot.softTopHQ10 must be below softTopLimitHQ10');
  less(F.floater.enterHQ10, F.floater.rideHQ10, 'floater.enterHQ10 must be below rideHQ10');
  less(F.floater.rideHQ10, F.lipFallQ10, 'floater.rideHQ10 must be below lipFallQ10');
  less(0, F.floater.dwellTicks, 'floater.dwellTicks must be positive');
  less(F.input.recentreMilli, 1001, 'input.recentreMilli must be 0..1000');
  less(F.assist.nearMm, F.assist.farMm, 'assist.nearMm must be below assist.farMm');
  less(F.assist.farMm, F.limit.aheadMm, 'limit.aheadMm must be beyond assist.farMm');
  less(F.flow.minTicks, F.flow.windowTicks, 'flow.minTicks must be below flow.windowTicks');
  less(0, F.flow.warmupReversals, 'flow.warmupReversals must be at least 1');
  if (F.rhythm !== undefined || F.momentum !== undefined) {   // rhythm pumping and the momentum reserve (Swift Rhythm.swift)
    const R = F.rhythm, M = F.momentum;
    need('$.rhythm', R, 'minSteerSwing maxSteerSwing minHalfTicks maxHalfTicks tolQ10 holdTolQ10 tolQ10PerSkill warmupHalves missesToStop exitHalfQ10 exitMinTicks periodFollowQ10 phaseLockQ10 fadeInPerTick fadeOutPerTick warmupWeightQ10 strokeMmps warmupPayQ10 releaseQ10 q10PerSkill resumeHalves resumeTicks');
    need('$.momentum', M, 'startQ10 releaseQ10 perStrokeQ10 avgTicks bandMmps fromSpeedPerS lossPerS decayPerS retainTicks pumpRetainTicks trickCost sustainPerS keepQ10 driveQ10 carryLeadMmps stallMmps stallLoss flatsLoss foamNearMm foamLoss franticLoss dragLossPerS chargeQ10 tubeExitGain tubeFallLoss');
    if (obj(R) && obj(M)) {
      for (const k of ['railBySwing', 'cadenceByHalfTicks', 'faceByHQ10', 'powerByFoamDistanceMm', 'powerBySectionQ10', 'powerByWaveMm', 'gainBySpeedQ10']) keys('$.rhythm.' + k, R[k]);
      for (const k of ['gainByMomQ10', 'speedByMomQ10']) keys('$.momentum.' + k, M[k]);
      ints('$.momentum.landGain', M.landGain, 4);
      less(0, R.minHalfTicks, 'rhythm.minHalfTicks must be positive');
      less(R.minHalfTicks, R.maxHalfTicks, 'rhythm.minHalfTicks must be below maxHalfTicks');
      atMost(R.tolQ10, R.holdTolQ10, 'rhythm.holdTolQ10 must be at least tolQ10 (it is easier to stay pumping than to start)');
      less(1, R.warmupHalves, 'rhythm.warmupHalves must be at least 2');
      less(0, R.missesToStop, 'rhythm.missesToStop must be at least 1');
      for (const k of ['releaseQ10', 'phaseLockQ10', 'periodFollowQ10']) { less(0, R[k], `rhythm.${k} must be positive`); atMost(R[k], 1024, `rhythm.${k} must be at most 1024`); }
      less(0, M.releaseQ10, 'momentum.releaseQ10 must be positive');
      less(0, M.avgTicks, 'momentum.avgTicks must be positive');
      atMost(M.startQ10, 1024, 'momentum.startQ10 must be at most 1024');
      if (M.gainByMomQ10.at(-1)[0] !== 1024 || M.gainByMomQ10.at(-1)[1] !== 0) out.push('momentum.gainByMomQ10 must reach 0 at 1024 (a full reserve takes nothing more)');
      atMost(M.speedByMomQ10.at(-1)[1], F.vCapMmps, 'momentum.speedByMomQ10 must stay at or under vCapMmps');
    }
  }
  less(0, F.input.rangePt, 'input.rangePt must be positive');
  less(1, F.input.flickTicks, 'input.flickTicks must be at least 2');
  less(0, F.input.flickPt, 'input.flickPt must be positive');
  if (F.input.sideSteerAxis !== undefined && F.input.sideSteerAxis !== 'diagonal') out.push('input.sideSteerAxis must be "diagonal" or absent');
  if (F.input.sideBrakeArcMilli !== undefined && !(Number.isInteger(F.input.sideBrakeArcMilli) && F.input.sideBrakeArcMilli >= 0)) out.push('input.sideBrakeArcMilli must be a whole number, 0 or more');
  atMost(F.combo.bufferTicks, 120, 'combo.bufferTicks must be at most 120');
  return out;
}

export function validatePresentation(P) {
  const out = [], int = v => Number.isInteger(v) && v >= 0, three = v => Array.isArray(v) && v.length === 3 && v.every(int);
  if (!three(P?.haptics?.tierStrengthMilli) || P.haptics.tierStrengthMilli.some(v => v > 1000)) out.push('haptics.tierStrengthMilli needs 3 values 0..1000');
  if (!Array.isArray(P?.haptics?.tierStyle) || P.haptics.tierStyle.length !== 3 || !P.haptics.tierStyle.every(s => ['light', 'medium', 'heavy'].includes(s))) out.push('haptics.tierStyle needs 3 of light, medium, heavy');
  for (const k of ['airExtraMilli', 'floaterStrengthMilli']) if (!int(P?.haptics?.[k])) out.push(`haptics.${k} must be a whole number`);
  if (!three(P?.camera?.tierZoomMilli) || P.camera.tierZoomMilli.some(v => v > 200)) out.push('camera.tierZoomMilli needs 3 values 0..200');
  if (!int(P?.camera?.durationMs)) out.push('camera.durationMs must be a whole number');
  for (const k of ['overTop', 'whiteWater']) {
    const W = P?.wipeout?.[k];
    const ok = W && int(W.durationMs) && Array.isArray(W.beats) && W.beats.every((b, i) => int(b.atMs) && b.atMs <= W.durationMs
      && int(b.strengthMilli) && b.strengthMilli <= 1000 && ['light', 'medium', 'heavy'].includes(b.style) && (i === 0 || b.atMs >= W.beats[i - 1].atMs));
    if (!ok) out.push(`wipeout.${k} needs durationMs and beats in time order`);
  }
  for (const k of ['tierCount', 'tierSpeedMmps', 'tierSizeMm']) if (!three(P?.spray?.[k])) out.push(`spray.${k} needs 3 values`);
  for (const k of ['minPeakHQ10', 'lifeMs', 'floaterCount', 'floaterEveryTicks']) if (!int(P?.spray?.[k])) out.push(`spray.${k} must be a whole number`);
  const R = P?.rider, hex = v => typeof v === 'string' && /^#[0-9A-Fa-f]{6}$/.test(v);
  if (typeof R?.variant !== 'string') out.push('rider.variant must name a sprite sheet variant');
  for (const [part, ramp] of Object.entries(R?.ramps || {})) if (!Array.isArray(ramp) || ramp.length !== 3 || !ramp.every(hex)) out.push(`rider.ramps.${part} needs 3 #RRGGBB colours`);
  if (!(R?.bodyHeightM > 0)) out.push('rider.bodyHeightM must be positive');
  for (const k of ['trim', 'swing', 'regather', 'boost', 'pump', 'paddle', 'hold', 'fall', 'gone', 'turn', 'stroke']) if (!int(R?.timingMs?.[k]) || R.timingMs[k] === 0) out.push(`rider.timingMs.${k} must be a positive whole number`);
  return out;
}

// Shape of data/lineup.json. `waveExists(file)` says whether a named WaveRecord is in data/waves.
export function validateLineup(L, waveExists = () => true) {
  const out = [], pos = (v) => Number.isInteger(v) && v > 0, int = (v) => Number.isInteger(v) && v >= 0;
  if (L?.status !== 'provisional') out.push('status must be "provisional" until the owner tunes it');
  if (!Array.isArray(L?.waves) || !L.waves.length) out.push('waves must list at least one WaveRecord file');
  else for (const f of L.waves) if (typeof f !== 'string' || !waveExists(f)) out.push(`waves: ${f} is not in data/waves`);
  for (const k of ['firstArrivalMs', 'intervalMs', 'approachMs', 'turnMs', 'catchWindowMs', 'catchLateMs', 'tapsBase', 'holdMs', 'popMs', 'missPaddleOutMs', 'decayMilliPerSec'])
    if (!pos(L?.[k])) out.push(`${k} must be a positive whole number`);
  if (!int(L?.tapsPerMetreOver1m)) out.push('tapsPerMetreOver1m must be a whole number');
  if (pos(L?.catchWindowMs) && pos(L?.approachMs) && L.catchWindowMs > L.approachMs) out.push('catchWindowMs cannot be longer than approachMs');
  if (pos(L?.intervalMs) && pos(L?.catchWindowMs) && L.intervalMs <= L.catchWindowMs + (L.catchLateMs || 0)) out.push('intervalMs must leave a gap between catch windows');
  if (L?.missPaddleOutMs !== 3000) out.push('missPaddleOutMs is 3000 (decisions brief 4a: a 3 second paddle-out)');
  return out;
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


export function validateProgression(P, boards) {
  const slug = label => label.replace(/ /g, '_');
  const out = [];
  const isInt = v => Number.isInteger(v);
  const nonNeg = (v, what) => { if (!isInt(v) || v < 0) out.push(`${what} must be a non-negative integer`); };
  if (!isInt(P.levelCap) || P.levelCap < 2) out.push('levelCap must be an integer >= 2');
  if (!Array.isArray(P.xpToNext) || P.xpToNext.length !== P.levelCap - 1) out.push('xpToNext needs one entry per level below the cap');
  else P.xpToNext.forEach((x, i) => { if (!isInt(x) || x <= 0) out.push(`xpToNext[${i}] must be a positive integer`); else if (i && x < P.xpToNext[i - 1]) out.push('xpToNext must not fall'); });
  const simStats = new Set(['skill', 'speed', 'style']), ids = new Set();
  for (const s of P.stats || []) {
    if (ids.has(s.id)) out.push(`duplicate stat ${s.id}`);
    ids.add(s.id);
    if (!simStats.has(s.simStat)) out.push(`stat ${s.id} maps to unknown rules stat ${s.simStat}`);
  }
  if (!ids.has('style')) out.push('a style stat is required (it carries the XP and coin bonus)');
  if (!isInt(P.maxRank) || P.maxRank < 1) out.push('maxRank must be a positive integer');
  if (!Array.isArray(P.rankToSim) || P.rankToSim.length !== P.maxRank + 1) out.push('rankToSim needs maxRank + 1 entries');
  else P.rankToSim.forEach((v, i) => { if (!isInt(v) || v < 1 || v > 10) out.push(`rankToSim[${i}] must be 1..10`); else if (i && v < P.rankToSim[i - 1]) out.push('rankToSim must not fall'); });
  nonNeg(P.styleBonusPermillePerRank, 'styleBonusPermillePerRank');
  nonNeg(P.resetFreeBelowLevel, 'resetFreeBelowLevel');
  nonNeg(P.resetCostCoins, 'resetCostCoins');
  const R = P.ride || {};
  for (const k of ['xpBase', 'coinsBase']) { if (!R[k] || !isInt(R[k].default)) out.push(`ride.${k}.default is required`); else for (const [o, v] of Object.entries(R[k])) nonNeg(v, `ride.${k}.${o}`); }
  for (const k of ['xpPerScorePoint', 'coinsPerScorePoint', 'scoreCapPoints']) nonNeg(R[k], `ride.${k}`);
  // Board classes (owner 2026-12-08): shortboard, fish, longboard are starters; midlength and gun are earned.
  // A class may lack art yet (the fish): its parts are checked, its class sprite is not.
  const classes = new Set(P.boardClasses || []);
  for (const c of boards.classes) if (!classes.has(c.label)) out.push(`boardClasses misses the art class ${c.label}`);
  const parts = { nose: boards.noses, tail: boards.tails, graphic: boards.graphics };
  const checkDesign = (b, where) => {
    if (!classes.has(b.cls)) out.push(`${where}: unknown class ${b.cls}`);
    for (const [k, list] of Object.entries(parts)) if (!list.some(x => slug(x.label) === b[k])) out.push(`${where}: unknown ${k} ${b[k]}`);
    if (!isInt(b.scheme) || b.scheme < 0 || b.scheme >= boards.schemes.length) out.push(`${where}: scheme out of range`);
  };
  const owned = new Set();
  for (const b of P.starterBoards || []) { checkDesign(b, `starter board ${b.cls}`); owned.add(b.cls); }
  for (const e of P.earnedBoards || []) {
    checkDesign(e.design, `earned board ${e.label}`); owned.add(e.design.cls);
    if (!e.when || (!isInt(e.when.level) && !isInt(e.when.careerTierComplete))) out.push(`earned board ${e.label}: needs when.level or when.careerTierComplete`);
  }
  for (const c of classes) if (!owned.has(c)) out.push(`class ${c} is neither a starter nor earned`);
  // Free Surf streak, caps, tier pay, Legend levels
  const S = P.streak || {};
  const steps = (S.labels || []).length;
  if (steps < 2) out.push('streak.labels needs at least 2 steps');
  for (const k of ['sessionScorePermille', 'xpBonusPermille', 'coinMultPermille']) {
    if (!Array.isArray(S[k]) || S[k].length !== steps || !S[k].every(isInt)) out.push(`streak.${k} needs one integer per step`);
    else if (S[k].some((v, i) => i && v < S[k][i - 1])) out.push(`streak.${k} must not fall`);
  }
  for (const o of S.grow || []) if ((S.reset || []).includes(o)) out.push(`streak: ${o} cannot both grow and reset`);
  const C = P.bonusCaps || {};
  if (!(C.xpBonusMaxPermille >= 0) || !(C.coinMultMaxPermille >= 1000)) out.push('bonusCaps need xpBonusMaxPermille >= 0 and coinMultMaxPermille >= 1000');
  const T = P.breakTierPayPermille || {};
  for (const k of ['xp', 'coins']) if (!Array.isArray(T[k]) || T[k].length !== 4 || !T[k].every(v => isInt(v) && v >= 1000)) out.push(`breakTierPayPermille.${k} needs 4 values >= 1000`);
  const L = P.legend || {};
  for (const k of ['xpPerLevel', 'coinsPerLevel', 'packEvery']) if (!isInt(L[k]) || L[k] <= 0) out.push(`legend.${k} must be a positive integer`);
  if (L.attributeTokens) out.push('owner: Legend levels give no tokens');
  // Level track: every level below the cap gets something; no stats on it (stats are earned only).
  const track = (P.levelTrack || {}).levels || {};
  const kinds = new Set(['cosmetic', 'pack', 'styleTrial', 'board', 'title', 'milestone']);
  for (const [lv, list] of Object.entries(track)) {
    if (!(+lv >= 2 && +lv <= P.levelCap)) out.push(`levelTrack: level ${lv} out of range`);
    for (const r of list) {
      if (!kinds.has(r.kind)) out.push(`levelTrack ${lv}: unknown kind ${r.kind}`);
      if (r.kind === 'cosmetic' && !(Array.isArray(r.choose) && r.choose.length)) out.push(`levelTrack ${lv}: a cosmetic needs a choose list`);
      if (r.kind === 'board') checkDesign(r.design || {}, `levelTrack ${lv} board`);
    }
  }
  for (let lv = 2; lv <= P.levelCap; lv++) if (!track[lv]) out.push(`levelTrack: level ${lv} gives nothing`);
  for (const k of (P.perks || [])) if (!ids.has(k.stat) || !(k.rank >= 1 && k.rank <= P.maxRank)) out.push(`perk ${k.id}: bad stat or rank`);
  const D = P.dailyGoals || {};
  if (!(D.count >= 1) || !Array.isArray(D.pool) || D.pool.length < D.count * 2) out.push('dailyGoals: need a pool at least twice the daily count');
  const turns = new Set(readJson('data/free.json').animations.turn.map(a => a.id));
  for (const u of P.animationUnlocks || []) {
    if (!turns.has(u.animation)) out.push(`animationUnlocks: unknown turn animation ${u.animation}`);
    if (!ids.has(u.stat)) out.push(`animationUnlocks ${u.animation}: unknown stat ${u.stat}`);
    if (!(u.rank >= 1 && u.rank <= P.maxRank)) out.push(`animationUnlocks ${u.animation}: rank must be 1..maxRank`);
    if (!(u.tier >= 0 && u.tier <= 2)) out.push(`animationUnlocks ${u.animation}: tier must be 0..2`);
  }
  return out;
}

export function validatePacks(P, boards) {
  const out = [];
  const slug = label => label.replace(/ /g, '_');
  const rarities = ['common', 'uncommon', 'rare', 'epic', 'legendary'];
  const sum = rarities.reduce((a, r) => a + (P.rarityPermille[r] | 0), 0);
  if (sum !== 1000) out.push(`rarityPermille must add up to 1000 (is ${sum})`);
  for (const r of rarities) if (!Number.isInteger(P.duplicateRefundCoins[r]) || P.duplicateRefundCoins[r] < 0) out.push(`duplicateRefundCoins.${r} missing`);
  for (const k of ['epicOrBetterWithin', 'legendaryWithin', 'boardWithin']) if (!(P.pity[k] >= 1)) out.push(`pity.${k} must be at least 1`);
  for (const p of P.packs) {
    if (!(p.priceCoins > 0 || p.purchasable === false) || !(p.items >= 1)) out.push(`pack ${p.id}: price and items must be positive`);
    if (!(p.boardPermille >= 0 && p.boardPermille <= 1000)) out.push(`pack ${p.id}: boardPermille must be 0..1000`);
  }
  for (const p of P.packs) {
    if (p.rarityPermille) {
      const t = rarities.reduce((a, r) => a + (p.rarityPermille[r] | 0), 0);
      if (t !== 1000) out.push(`pack ${p.id}: rarityPermille must add up to 1000 (is ${t})`);
    }
  }
  const E = P.earnedChance;
  if (E) {
    if (!P.packs.some(p => p.id === E.packId)) out.push(`earnedChance.packId ${E.packId} is not a pack`);
    if (!(E.startPermille >= 0 && E.startPermille <= E.maxPermille && E.maxPermille <= 1000 && E.perRidePermille > 0)) out.push('earnedChance: need 0 <= start <= max <= 1000 and perRide > 0');
  }
  return out;
}

// Shape of data/collection.json (boards and wearables). Board parts must exist in art/boards/index.json, except the
// class outline of a class whose art is still pending (fish).
export function validateCollection(C, boards) {
  const out = [];
  const slug = label => label.replace(/ /g, '_');
  const has = (list, v) => list.some(x => slug(x.label) === v);
  const rarities = ['common', 'uncommon', 'rare', 'epic', 'legendary'];
  const classes = C.boards.classes.map(c => c.id);
  const ids = new Set();
  const once = (id) => { if (ids.has(id)) out.push(`duplicate id ${id}`); ids.add(id); };
  for (const c of C.boards.classes) {
    for (const n of c.noses) if (!has(boards.noses, n)) out.push(`class ${c.id}: unknown nose ${n}`);
    for (const t of c.tails) if (!has(boards.tails, t)) out.push(`class ${c.id}: unknown tail ${t}`);
  }
  for (const f of C.boards.fixed) {
    once(f.id);
    if (!['common', 'uncommon', 'rare'].includes(f.rarity)) out.push(`fixed board ${f.id}: fixed designs are Common to Rare`);
    const b = f.board;
    if (!classes.includes(b.cls)) out.push(`fixed board ${f.id}: unknown class ${b.cls}`);
    if (f.art === 'drawn' && !has(boards.classes, b.cls)) out.push(`fixed board ${f.id}: class ${b.cls} has no art`);
    if (!has(boards.noses, b.nose) || !has(boards.tails, b.tail) || !has(boards.graphics, b.graphic)) out.push(`fixed board ${f.id} uses an unknown part`);
    if (!(b.scheme >= 0 && b.scheme < boards.schemes.length)) out.push(`fixed board ${f.id}: scheme out of range`);
  }
  const G = C.boards.generated;
  for (const [r, gs] of Object.entries(G.graphics)) {
    if (!['epic', 'legendary'].includes(r)) out.push(`generated.${r}: only Epic and Legendary are generated`);
    for (const g of gs) if (!has(boards.graphics, g)) out.push(`generated.${r}: unknown graphic ${g}`);
  }
  if (G.schemes !== boards.schemes.length) out.push('generated.schemes must match the board schemes');
  for (const c of C.cosmetics) {
    once(c.id);
    if (!rarities.includes(c.rarity)) out.push(`cosmetic ${c.id}: unknown rarity`);
    if (!C.slots[c.slot]) out.push(`cosmetic ${c.id}: unknown slot ${c.slot}`);
    if (c.recolourable !== ['common', 'uncommon', 'rare'].includes(c.rarity)) out.push(`cosmetic ${c.id}: colour rule (C-R recolourable, Epic/Legendary fixed)`);
    if (!Array.isArray(c.sources) || !c.sources.length) out.push(`cosmetic ${c.id}: needs sources`);
  }
  for (const s of C.sets) for (const i of s.items) if (!C.cosmetics.some(c => c.id === i)) out.push(`set ${s.id}: unknown item ${i}`);
  return out;
}

// Shape of data/store.json against the packs' rarities.
export function validateStore(S) {
  const out = [];
  const rarities = ['common', 'uncommon', 'rare', 'epic', 'legendary'];
  for (const r of rarities) if (!(S.prices.cosmetic[r] > 0)) out.push(`prices.cosmetic.${r} must be positive`);
  if ('legendary' in S.prices.board) out.push('Legendary boards are never sold');
  for (const k of ['weekly', 'daily']) {
    const t = rarities.reduce((a, r) => a + (S[k].rarityPermille[r] | 0), 0);
    if (t !== 1000) out.push(`${k}.rarityPermille must add up to 1000 (is ${t})`);
    if (!(S[k].boardSlots <= S[k].slots)) out.push(`${k}: boardSlots must not exceed slots`);
  }
  if (!Number.isInteger(S.epochUTC) || S.epochUTC % 86400 !== 0) out.push('epochUTC must be a UTC midnight');
  for (const p of S.passes) if (p.scope === 'career') out.push(`pass ${p.id}: passes never open Career`);
  return out;
}

// Unlock fields of data/riding_styles.json (WS04 owns unlock; WS01 owns the body-expression fields).
export function validateStyleUnlocks(R) {
  const out = [];
  const seen = new Set();
  if (!R.styles.some(s => s.id === R.defaultStyle)) out.push(`defaultStyle ${R.defaultStyle} is not a style`);
  for (const s of R.styles) {
    if (seen.has(s.id)) out.push(`style ${s.id} twice`);
    seen.add(s.id);
    const u = s.unlock || {};
    if (!Number.isInteger(u.styleRank) || u.styleRank < 0 || !Number.isInteger(u.coins) || u.coins < 0) out.push(`style ${s.id}: unlock needs styleRank and coins`);
    if (s.id !== R.defaultStyle && !(u.coins > 0)) out.push(`style ${s.id}: only the default style is free`);
  }
  if (R.performanceIdentical !== true) out.push('riding styles must never change performance');
  return out;
}

// data/arcade.json: integers only; the multiplier steps rise; every goal kind is known and the pool can fill a run with
// distinct kinds from the start; family goals name a family that exists; unlocks name real board classes in rising order.
export function validateArcade(A, BC, F) {
  const out = [];
  const int = (k, min) => { if (!Number.isInteger(A[k]) || A[k] < min) out.push(`${k} must be an integer >= ${min}`); };
  const walk = (v, p) => {
    if (typeof v === 'number' && !Number.isInteger(v)) out.push(`${p} must be an integer`);
    else if (Array.isArray(v)) v.forEach((x, i) => walk(x, `${p}[${i}]`));
    else if (v && typeof v === 'object') for (const k of Object.keys(v)) walk(v[k], `${p}.${k}`);
  };
  walk(A, '$');
  int('version', 1); int('runSeconds', 10); int('comboTimeoutMs', 500); int('wipeoutCostMs', 0); int('milliPerPoint', 1);
  int('minMovePoints', 0); int('barrelBasePoints', 0); int('barrelPointsPerSecond', 0); int('barrelComboMoves', 1); int('goalsPerRun', 1);
  if (A.wipeoutCostMs >= A.runSeconds * 1000) out.push('wipeoutCostMs must be less than the run');
  if (typeof A.repeatsBuildCombo !== 'boolean') out.push('repeatsBuildCombo must be boolean');
  const steps = A.multiplierAt || [];
  if (!Array.isArray(steps) || !steps.length) out.push('multiplierAt must be a non-empty array');
  else steps.forEach((n, i) => { if (!(n >= 1) || (i && n <= steps[i - 1])) out.push('multiplierAt must rise from 1 or more'); });
  const rep = A.repeatPermille || [];
  if (!rep.length || rep[0] !== 1000) out.push('repeatPermille[0] must be 1000 (the first landing pays in full)');
  rep.forEach((n, i) => { if (!(n >= 0 && n <= 1000) || (i && n > rep[i - 1])) out.push('repeatPermille must fall from 1000 and stay in 0..1000'); });
  const rulesNames = new Set([...(F.air?.names || []), ...Object.values(F.tricks || {}).flatMap(t => [...(t.names || []), ...(t.extend?.names || [])]), 'floater']);
  const families = new Set([...Object.values(A.trickFamilies || {}), 'barrel']);
  for (const n of Object.keys(A.trickFamilies || {})) if (!rulesNames.has(n)) out.push(`trickFamilies: ${n} is not a trick name in free.json`);
  const kinds = ['score', 'multiplier', 'variety', 'family', 'barrel', 'clean'];
  const ids = new Set();
  for (const g of A.goals || []) {
    if (typeof g.id !== 'string' || !g.id) { out.push('every goal needs an id'); continue; }
    if (ids.has(g.id)) out.push(`goal ${g.id}: duplicate id`); ids.add(g.id);
    if (!kinds.includes(g.kind)) out.push(`goal ${g.id}: unknown kind ${g.kind}`);
    if (!(Number.isInteger(g.target) && g.target >= 1)) out.push(`goal ${g.id}: target must be a positive integer`);
    if (typeof g.text !== 'string' || !g.text) out.push(`goal ${g.id}: text missing`);
    if (g.kind === 'family' && !families.has(g.family)) out.push(`goal ${g.id}: unknown family ${g.family}`);
    if (g.kind !== 'family' && g.family !== undefined) out.push(`goal ${g.id}: only family goals name a family`);
    if (g.kind === 'multiplier' && g.target > steps.length + 1) out.push(`goal ${g.id}: x${g.target} is above the cap x${steps.length + 1}`);
    if (g.minStars !== undefined && !(Number.isInteger(g.minStars) && g.minStars >= 0)) out.push(`goal ${g.id}: minStars must be a non-negative integer`);
  }
  const firstKinds = new Set((A.goals || []).filter(g => !(g.minStars > 0)).map(g => g.kind));
  if (firstKinds.size < A.goalsPerRun) out.push(`a new player needs goals of ${A.goalsPerRun} different kinds (has ${firstKinds.size})`);
  const boards = new Set((BC.classes || []).map(c => c.id));
  const un = A.unlocks || [];
  if (!un.length || un[0].stars !== 0) out.push('the first unlock must be at 0 stars (a starter board)');
  un.forEach((u, i) => {
    if (!boards.has(u.board)) out.push(`unlock ${u.board} is not a board class in board_classes.json`);
    if (i && u.stars <= un[i - 1].stars) out.push('unlock stars must rise');
  });
  if (new Set(un.map(u => u.board)).size !== un.length) out.push('each board unlocks once');
  if (/trestles/i.test(JSON.stringify(A))) out.push('owner 2026-12-20: the arcade data names no surf spot');
  return out;
}

// data/monetization.json must stay dormant until the owner approves launch monetization.
export function validateMonetization(M) {
  const out = [];
  if (M.purchasesEnabled !== false) out.push('purchasesEnabled must be false (beta is earned-only)');
  if (M.adsEnabled !== false) out.push('adsEnabled must be false');
  if (M.earnedOnly !== true) out.push('earnedOnly must be true');
  for (const a of M.adPlacements) if (a.format !== 'rewarded') out.push(`ad ${a.id}: rewarded ads only`);
  return out;
}

// data/product_scope.json: every system switch is a boolean; the play break is a known break; the fallback and hidden
// breaks have wave data (they are what Play Now surfs until the play break has waves, and what regression tests ride).
export function validateProductScope(P, B, C) {
  const out = [];
  const systems = ['career', 'contests', 'xp', 'attributes', 'currency', 'packs', 'shop', 'progressionUnlocks', 'dailyGoals', 'extraBreaks'];
  for (const k of systems) if (typeof P.systems?.[k] !== 'boolean') out.push(`systems.${k} must be boolean`);
  for (const k of Object.keys(P.systems || {})) if (!systems.includes(k)) out.push(`systems.${k} is not a known system`);
  if (typeof P.allContentFree !== 'boolean') out.push('allContentFree must be boolean');
  for (const k of ['id', 'playBreak', 'playBreakName', 'fallbackBreak']) if (typeof P[k] !== 'string' || !P[k]) out.push(`${k} must be a non-empty string`);
  const playable = new Set(B.breaks.filter(b => b.status === 'playable').map(b => b.id));
  const known = new Set([...B.breaks.map(b => b.id), ...C.breaks.map(b => b.id)]);
  if (!known.has(P.playBreak)) out.push(`playBreak ${P.playBreak} is not in breaks.json or campaign.json`);
  if (!playable.has(P.fallbackBreak)) out.push(`fallbackBreak ${P.fallbackBreak} has no wave data (breaks.json status playable)`);
  if (!Array.isArray(P.hiddenBreaks)) out.push('hiddenBreaks must be an array');
  else for (const h of P.hiddenBreaks) {
    if (!B.breaks.some(b => b.id === h)) out.push(`hidden break ${h} is not in breaks.json: hidden breaks are kept, never deleted`);
    if (h === P.playBreak) out.push(`playBreak ${h} cannot be hidden`);
  }
  return out;
}
