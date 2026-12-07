// The shortboard move table: reports/surf-moves-and-animation.md, "The 15 opportunities", built with the rules of
// briefs/sprite-pipeline-brief.md. Every pose is authored on a LEFT-hand wave. FS = frontside pose rendered goofy;
// BS = backside pose rendered regular. Rights are the lefts mirrored at run time. A BS pose is never a mirrored FS pose.
// Shared drawings (prone paddle, both wipeouts) are one pose drawn into both rows.
//
// Pose fields: th heading, pi pitch, ro bank toward the wave (deg); P hips; hy hip yaw; sp spine; sw/st shoulder yaw and
// tilt; hf/hb front and back hand targets; lk look; kb/kf knee hints; fa/ba ankle targets (default: on the deck);
// board {at,th,pi,ro} board apart from the body; show groups to keep; clip hide below a line. Units: body heights,
// X toward the nose, Y toward the toes, Z up.
import { POSES, SNAP, mixPose, snapAt } from './rig.mjs';

const clone = (p) => JSON.parse(JSON.stringify(p));
const noFx = (p) => { const o = clone(p); delete o.fx; delete o.lift; return o; };
const edit = (base, changes) => Object.assign(noFx(base), changes);

// ---------- approved at M2: do not change without the owner (tests/approved.json guards the pixels) ----------
// BS C: approved at M2, deepened at the owner's request after review so the drive frame differs from trim
// (recorded in tests/approved.json "changes").
const C_BS = (() => {
  const p = clone(POSES.trimBS);
  p.th = -10; p.pi = -12;
  p.P = [0.02, -0.04, 0.22];
  p.sp = [0.45, 0.05, 0.85];
  p.hf = [0.5, -0.12, 0.3];
  p.hb = [-0.18, 0.2, 0.24];
  delete p.fx;
  return p;
})();
const SNAP_WHIP_BS = (() => {
  const p = mixPose(POSES.bottomBS, POSES.topBS, 0.5);
  p.th = 80;
  p.pi = 48;
  p.hf = [0.40, -0.06, 0.74];
  delete p.fx;
  return p;
})();

// ---------- 1 takeoff ----------
const PRONE = {
  th: 35, pi: 0, ro: 0, P: [-0.14, 0, 0.1], hy: 90, sp: [1, 0, 0.1], sw: 90, st: 0,
  hf: [0.36, 0.2, -0.02], hb: [0.02, -0.22, 0.06], lk: [1, 0, 0.35],
  fa: [-0.58, 0.06, 0.07], ba: [-0.58, -0.06, 0.07], kf: [0, 0, 1], kb: [0, 0, 1],
};
const LUNGE_FS = { th: -30, pi: -16, ro: 4, P: [0.06, 0.05, 0.27], hy: -10, sp: [0.32, 0.18, 0.93], sw: -20, st: 0,
  hf: [0.52, 0.18, 0.55], hb: [-0.24, 0.3, 0.36], lk: [1, 0.3, 0.1] };
const LUNGE_BS = { th: -30, pi: -16, ro: 4, P: [0.04, -0.02, 0.26], hy: -10, sp: [0.42, 0.25, 0.87], sw: -25, st: 0,
  hf: [0.46, -0.15, 0.5], hb: [0.02, 0.15, 0.05], lk: [1, -0.25, 0.1] };

// ---------- 3 pump ----------
const PUMP_TALL_FS = { th: 30, pi: 12, ro: 8, P: [-0.02, 0.05, 0.43], hy: -10, sp: [0.1, 0.12, 1], sw: -15, st: 0,
  hf: [0.5, 0.2, 0.66], hb: [0.08, 0.3, 0.6], lk: [1, 0.35, 0.15] };
const PUMP_TALL_BS = { th: 30, pi: 12, ro: 8, P: [-0.02, -0.04, 0.42], hy: -8, sp: [0.08, 0.05, 1], sw: -28, st: 0,
  hf: [0.42, -0.05, 0.56], hb: [-0.18, 0.1, 0.5], lk: [1, -0.3, 0.1] };

// ---------- 4 bottom turn (hold = reference; lean = halfway between trim and hold) ----------
const BOTTOM_LEAN_FS = noFx(mixPose(POSES.trimFS, POSES.bottomFS, 0.5));
const BOTTOM_LEAN_BS = noFx(mixPose(POSES.trimBS, POSES.bottomBS, 0.5));

// ---------- 7 cutback (FS heel rail, looking back; BS toe rail, facing the foam) ----------
const CUT_WHIP_FS = { th: -50, pi: -8, ro: -25, P: [0, -0.03, 0.34], hy: -15, sp: [0.1, -0.2, 0.95], sw: -40, st: 0,
  hf: [0.4, -0.35, 0.5], hb: [-0.35, 0, 0.55], lk: [0.7, -0.6, 0] };
const CUT_PAUSE_FS = { th: -110, pi: -5, ro: -32, P: [0, -0.05, 0.3], hy: -20, sp: [0.1, -0.35, 0.9], sw: -55, st: 0,
  hf: [0.45, -0.3, 0.35], hb: [-0.3, -0.1, 0.5], lk: [0.8, -0.4, 0] };
const CUT_WHIP_BS = { th: -50, pi: -8, ro: -22, P: [0, 0.05, 0.32], hy: -10, sp: [0.2, 0.2, 0.95], sw: -15, st: 0,
  hf: [0.42, 0.2, 0.45], hb: [-0.3, -0.2, 0.5], lk: [0.8, 0.4, 0.1] };
const CUT_PAUSE_BS = { th: -110, pi: -5, ro: -30, P: [-0.02, 0.08, 0.28], hy: -10, sp: [0.25, 0.3, 0.9], sw: -10, st: 0,
  hf: [0.45, 0.3, 0.3], hb: [-0.25, -0.1, 0.5], lk: [0.9, 0.3, 0] };

// ---------- 6 held wrap (middle of a roundhouse) ----------
const WRAP_FS = { th: -150, pi: -5, ro: -38, P: [0, -0.06, 0.28], hy: -20, sp: [0.1, -0.35, 0.9], sw: -60, st: 0,
  hf: [0.1, -0.45, 0.4], hb: [-0.35, 0.1, 0.45], lk: [0.2, -0.9, 0] };
const WRAP_BS = { th: -150, pi: -5, ro: -36, P: [-0.02, 0.08, 0.27], hy: -10, sp: [0.25, 0.35, 0.9], sw: -10, st: 0,
  hf: [0.45, 0.25, 0.35], hb: [-0.3, -0.1, 0.45], lk: [0.9, 0.35, 0] };

// ---------- 8 carve (whole body over the rail, front hand pointing down the face) ----------
const CARVE_WHIP_FS = { th: 10, pi: 15, ro: -25, P: [0, -0.03, 0.33], hy: -15, sp: [0.1, -0.25, 0.95], sw: -35, st: 0,
  hf: [0.45, -0.3, 0.4], hb: [-0.3, 0.1, 0.5], lk: [0.8, -0.4, 0] };
const CARVE_PAUSE_FS = { th: -60, pi: -10, ro: -45, P: [0, -0.06, 0.27], hy: -15, sp: [0.15, -0.45, 0.85], sw: -40, st: 0,
  hf: [0.5, -0.35, 0.15], hb: [-0.3, 0.15, 0.55], lk: [0.8, -0.5, -0.3] };
const CARVE_WHIP_BS = { th: 10, pi: 15, ro: -25, P: [0, 0.05, 0.33], hy: -10, sp: [0.2, 0.25, 0.95], sw: -15, st: 0,
  hf: [0.45, 0.25, 0.35], hb: [-0.3, -0.15, 0.5], lk: [0.8, 0.3, 0] };
const CARVE_PAUSE_BS = { th: -60, pi: -10, ro: -45, P: [0, 0.08, 0.26], hy: -10, sp: [0.3, 0.4, 0.85], sw: -10, st: 0,
  hf: [0.5, 0.3, 0.12], hb: [-0.3, -0.15, 0.5], lk: [0.8, 0.4, -0.3] };

// ---------- 10 floater (nose-up climb, flat on top; BS tail drops more) ----------
const FLOAT_CLIMB_FS = { th: 60, pi: 35, ro: 0, P: [0, 0.05, 0.33], hy: -10, sp: [0.2, 0.1, 0.97], sw: -20, st: 0,
  hf: [0.45, 0.15, 0.55], hb: [-0.2, 0.2, 0.5], lk: [0.8, 0.2, 0.1] };
const FLOAT_FLAT_FS = { th: -5, pi: 0, ro: -5, P: [0, 0.04, 0.27], hy: -10, sp: [0.3, 0.05, 0.95], sw: -20, st: 0,
  hf: [0.5, 0.25, 0.4], hb: [0.12, 0.38, 0.36], lk: [1, 0.25, 0] };
const FLOAT_CLIMB_BS = { th: 60, pi: 35, ro: 0, P: [0, -0.03, 0.33], hy: -8, sp: [0.2, 0.05, 0.97], sw: -25, st: 0,
  hf: [0.45, -0.1, 0.55], hb: [-0.2, 0.15, 0.5], lk: [0.8, -0.25, 0.1] };
const FLOAT_FLAT_BS = { th: -5, pi: 10, ro: -5, P: [0, -0.03, 0.27], hy: -8, sp: [0.3, 0.02, 0.95], sw: -25, st: 0,
  hf: [0.42, -0.3, 0.45], hb: [-0.1, 0.35, 0.45], lk: [1, -0.25, 0] };

// ---------- 11 air (tuck = reference; pop = tuck extended) ----------
const airPop = (base, side) => {
  const p = clone(base); p.P = [p.P[0], p.P[1], 0.38]; p.lift = 0.2;
  if (side === 'FS') p.hf = [0.42, -0.18, 0.42]; // owner: lower the arm that pointed straight up
  return p;
};
// A real tuck: hips dropped to the board so the knees come up to the chest, the board drawn up under the feet
// (higher lift), the spine folded over the knees, hands in by the knees.
const airTuck = (base, side) => {
  const p = noFx(base);
  p.th = 18; p.pi = 10; p.ro = -30; // board levelled and pulled up under the feet
  p.P = [0.02, 0.05, 0.13]; p.lift = 0.55;
  p.kf = [0.2, 0.5, 1]; p.kb = [0.2, 0.5, 1]; // knees bend up, toward the chest
  p.sp = [0.6, 0.15, 0.75];
  p.hf = side === 'FS' ? [0.22, 0.12, 0.22] : [0.2, -0.05, 0.22];
  p.hb = side === 'FS' ? [-0.1, 0.18, 0.2] : [-0.12, 0.05, 0.22];
  return p;
};

// ---------- 13 hand drag (FS trailing hand in the wall; BS butt and thigh into the wall) ----------
const DRAG_FS = { th: 5, pi: 0, ro: 25, P: [-0.02, 0.1, 0.3], hy: -10, sp: [0.1, 0.45, 0.88], sw: -25, st: 0,
  hf: [0.4, 0.1, 0.5], hb: [-0.08, 0.48, 0.0], lk: [1, 0.3, 0] };
const DRAG_BS = { th: 5, pi: 0, ro: 20, P: [-0.04, -0.1, 0.21], hy: -10, sp: [0.3, 0.15, 0.9], sw: -20, st: 0,
  hf: [0.45, 0.05, 0.4], hb: [-0.25, -0.25, 0.15], lk: [1, -0.2, 0.05] };

// ---------- 14 wipeout over the top (shared) ----------
const WIPE_TOP_STRANDED = { th: 70, pi: 50, ro: -25, P: [0.02, 0, 0.4], hy: -10, sp: [-0.15, 0, 1], sw: -20, st: 0,
  hf: [0.3, -0.4, 0.7], hb: [-0.35, 0.35, 0.75], lk: [0.5, 0, 0.3] };
const WIPE_TOP_SEPARATE = { th: 40, pi: 20, ro: -40, P: [0, 0, 0.42], hy: 20, sp: [-0.3, 0.1, 0.95], sw: 10, st: 0.2,
  hf: [0.2, -0.45, 0.65], hb: [-0.25, 0.4, 0.7], lk: [0.3, 0, 0.6], fa: [0.12, 0.08, 0.12], ba: [-0.15, -0.05, 0.2],
  board: { at: [0.1, -0.35, -0.25], th: 90, pi: 60, ro: -60 } };
const WIPE_TOP_GONE = { th: 0, pi: 0, ro: 0, P: [0, 0, 0.4], hy: 0, sp: [0, 0, 1], sw: 0, st: 0,
  hf: [0.3, 0, 0.5], hb: [-0.3, 0, 0.5], lk: [1, 0, 0], show: ['board'],
  board: { at: [0, 0, 0], th: 100, pi: 15, ro: 180 } };

// ---------- 15 wipeout in white water (shared) ----------
const WIPE_WW_BUCKED = { th: -45, pi: -25, ro: 0, P: [0.12, 0, 0.4], hy: -10, sp: [0.6, 0.15, 0.75], sw: -10, st: 0,
  hf: [0.32, 0.12, 0.72], hb: [0.18, -0.14, 0.75], lk: [1, 0, -0.2] };
const WIPE_WW_SWALLOWED = { th: -45, pi: 0, ro: 0, P: [0.1, 0, 0.15], hy: -10, sp: [0.8, 0, 0.3], sw: -10, st: 0,
  hf: [0.1, 0.1, 0.95], hb: [0.2, -0.1, 0.05], lk: [1, 0, -0.3], clip: -0.3,
  show: ['armF', 'armB', 'torso', 'legF', 'legB', 'board'],
  board: { at: [0.45, -0.3, 0.3], th: -45, pi: 45, ro: 0 } };
const WIPE_WW_POPOUT = { th: 0, pi: 0, ro: 0, P: [0, 0, 0.4], hy: 0, sp: [0, 0, 1], sw: 0, st: 0,
  hf: [0.3, 0, 0.5], hb: [-0.3, 0, 0.5], lk: [1, 0, 0], show: ['board'], clip: 0.05,
  board: { at: [0, 0, 0.15], th: -70, pi: 40, ro: 10 } };

// ---------- drawings: column id -> { FS, BS } or { shared } ----------
// src: where the pose comes from. prov: authored here (provisional). video: the report lists it under
// "What could not be verified and needs video reference".
export const DRAWINGS = {
  trim:          { FS: POSES.trimFS, BS: POSES.trimBS, src: 'POSES.trimFS / POSES.trimBS', approved: true },
  C:             { FS: SNAP[5][1], BS: C_BS, src: 'SNAP[5] / authored at M2', approved: true, prov: ['BS'] },
  snap_whip:     { FS: SNAP[2][1], BS: SNAP_WHIP_BS, src: 'SNAP[2] / authored at M2', approved: true, prov: ['BS'], video: ['BS'] },
  snap_pause:    { FS: SNAP[3][1], BS: POSES.topBS, src: 'SNAP[3] / POSES.topBS', approved: true, video: ['BS'] },
  bottom_lean:   { FS: BOTTOM_LEAN_FS, BS: BOTTOM_LEAN_BS, src: 'mixPose(trim, bottom, 0.5)', prov: ['FS', 'BS'] },
  bottom_hold:   { FS: noFx(POSES.bottomFS), BS: noFx(POSES.bottomBS), src: 'POSES.bottomFS / POSES.bottomBS' },
  air_pop:       { FS: airPop(POSES.airFS, 'FS'), BS: airPop(POSES.airBS, 'BS'), src: 'POSES.air* with P[2] 0.38, lift 0.2, FS arm lowered', prov: ['FS', 'BS'], video: ['FS', 'BS'] },
  air_tuck:      { FS: airTuck(POSES.airFS, 'FS'), BS: airTuck(POSES.airBS, 'BS'), src: 'authored: tuck from POSES.air*', prov: ['FS', 'BS'], video: ['FS', 'BS'] },
  prone:         { shared: PRONE, src: 'authored', prov: ['shared'], video: ['shared'] },
  lunge:         { FS: LUNGE_FS, BS: LUNGE_BS, src: 'authored', prov: ['FS', 'BS'], video: ['FS', 'BS'] },
  pump_tall:     { FS: PUMP_TALL_FS, BS: PUMP_TALL_BS, src: 'authored', prov: ['FS', 'BS'], video: ['FS', 'BS'] },
  cutback_whip:  { FS: CUT_WHIP_FS, BS: CUT_WHIP_BS, src: 'authored', prov: ['FS', 'BS'] },
  cutback_pause: { FS: CUT_PAUSE_FS, BS: CUT_PAUSE_BS, src: 'authored', prov: ['FS', 'BS'] },
  carve_whip:    { FS: CARVE_WHIP_FS, BS: CARVE_WHIP_BS, src: 'authored', prov: ['FS', 'BS'], video: ['BS'] },
  carve_pause:   { FS: CARVE_PAUSE_FS, BS: CARVE_PAUSE_BS, src: 'authored', prov: ['FS', 'BS'], video: ['BS'] },
  wrap:          { FS: WRAP_FS, BS: WRAP_BS, src: 'authored', prov: ['FS', 'BS'] },
  floater_climb: { FS: FLOAT_CLIMB_FS, BS: FLOAT_CLIMB_BS, src: 'authored', prov: ['FS', 'BS'] },
  floater_flat:  { FS: FLOAT_FLAT_FS, BS: FLOAT_FLAT_BS, src: 'authored', prov: ['FS', 'BS'] },
  tube:          { FS: noFx(POSES.barrelFS), BS: noFx(POSES.barrelBS), src: 'POSES.barrelFS / POSES.barrelBS', video: ['BS'] },
  drag:          { FS: DRAG_FS, BS: DRAG_BS, src: 'authored', prov: ['FS', 'BS'], video: ['FS', 'BS'] },
  wipe_top_stranded: { shared: WIPE_TOP_STRANDED, src: 'authored', prov: ['shared'], video: ['shared'] },
  wipe_top_separate: { shared: WIPE_TOP_SEPARATE, src: 'authored', prov: ['shared'], video: ['shared'] },
  wipe_top_gone:     { shared: WIPE_TOP_GONE, src: 'authored', prov: ['shared'], video: ['shared'] },
  wipe_ww_bucked:    { shared: WIPE_WW_BUCKED, src: 'authored', prov: ['shared'], video: ['shared'] },
  wipe_ww_swallowed: { shared: WIPE_WW_SWALLOWED, src: 'authored', prov: ['shared'], video: ['shared'] },
  wipe_ww_popout:    { shared: WIPE_WW_POPOUT, src: 'authored', prov: ['shared'], video: ['shared'] },
};

export const SIDES = ['FS', 'BS'];
// Key drawings: brief order first, then the rest of the set. In-betweens are appended after these (see below), so
// no key drawing ever moves on the sheet.
export const KEY_COLUMNS = ['trim', 'C', 'snap_whip', 'snap_pause', 'bottom_lean', 'bottom_hold', 'air_pop', 'air_tuck',
  'prone', 'lunge', 'pump_tall', 'cutback_whip', 'cutback_pause', 'carve_whip', 'carve_pause', 'wrap',
  'floater_climb', 'floater_flat', 'tube', 'drag',
  'wipe_top_stranded', 'wipe_top_separate', 'wipe_top_gone', 'wipe_ww_bucked', 'wipe_ww_swallowed', 'wipe_ww_popout'];

// Key moves in the order of the report's table. Phases name the viewer timing for each frame.
const KEY_MOVES = {
  takeoff:        { opportunity: 1, frames: ['prone', 'lunge', 'C'], phases: ['paddle', 'regather', 'boost'], shared: ['prone'] },
  trim:           { opportunity: 2, frames: ['trim'], phases: ['trim'], held: 'trim' },
  pump:           { opportunity: 3, frames: ['pump_tall', 'C'], phases: ['pump', 'pump'] },
  bottom_turn:    { opportunity: 4, frames: ['bottom_lean', 'bottom_hold', 'pump_tall'], phases: ['swing', 'regather', 'boost'] },
  snap:           { opportunity: 5, frames: ['snap_whip', 'snap_pause', 'C'], phases: ['swing', 'regather', 'boost'] },
  held_wrap:      { opportunity: 6, frames: ['cutback_whip', 'wrap', 'cutback_pause', 'C'], phases: ['swing', 'hold', 'regather', 'boost'], held: 'wrap' },
  cutback:        { opportunity: 7, frames: ['cutback_whip', 'cutback_pause', 'C'], phases: ['swing', 'regather', 'boost'] },
  carve:          { opportunity: 8, frames: ['carve_whip', 'carve_pause', 'C'], phases: ['swing', 'regather', 'boost'] },
  regather_drive: { opportunity: 9, frames: ['C', 'pump_tall'], phases: ['boost', 'pump'] },
  floater:        { opportunity: 10, frames: ['floater_climb', 'floater_flat', 'C'], phases: ['swing', 'regather', 'boost'] },
  air:            { opportunity: 11, frames: ['air_pop', 'air_tuck', 'C'], phases: ['swing', 'regather', 'boost'] },
  tube:           { opportunity: 12, frames: ['tube'], phases: ['hold'], held: 'tube' },
  hand_drag:      { opportunity: 13, frames: ['drag'], phases: ['hold'], held: 'drag' },
  wipeout_over_top:   { opportunity: 14, frames: ['wipe_top_stranded', 'wipe_top_separate', 'wipe_top_gone'], phases: ['fall', 'fall', 'gone'],
    shared: ['wipe_top_stranded', 'wipe_top_separate', 'wipe_top_gone'] },
  wipeout_whitewater: { opportunity: 15, frames: ['wipe_ww_bucked', 'wipe_ww_swallowed', 'wipe_ww_popout'], phases: ['fall', 'fall', 'gone'],
    shared: ['wipe_ww_bucked', 'wipe_ww_swallowed', 'wipe_ww_popout'] },
};

// ---------- in-betweens: one after every key drawing ----------
// Each starts as a blend of its two neighbours (t = 0.5) and is then corrected by hand where the blend looks wrong
// (FIX below). A move's last key leads into trim. A held key gets a "breathing" drawing instead: a small shift that
// the game can alternate with the key while the thumb holds. All in-betweens are provisional.
const DEF = { fa: [0.23, 0, 0.035], ba: [-0.27, 0, 0.035], kf: [0.35, 1, 0.25], kb: [-0.35, 1, 0.25], lift: 0, st: 0 };
const lerp = (a, b, t) => a + (b - a) * t;
export function blend(a, b, t = 0.5) {
  const o = {};
  for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) {
    if (k === 'fx' || k === 'show' || k === 'clip') continue; // never blended; set by hand where needed
    if (k === 'board') {
      const at = (p) => p.board || { at: [0, 0, 0], th: p.th, pi: p.pi, ro: p.ro };
      o.board = blend(at(a), at(b), t);
      continue;
    }
    const x = a[k] ?? DEF[k], y = b[k] ?? DEF[k];
    if (x === undefined || y === undefined) { o[k] = x ?? y; continue; }
    o[k] = Array.isArray(x) ? x.map((v, i) => lerp(v, y[i], t)) : lerp(x, y, t);
  }
  return o;
}
// A shared pose is rendered regular. To blend it with a frontside (goofy) pose, mirror its body across the board first.
function yFlip(p) {
  const o = clone(p);
  for (const k of ['P', 'sp', 'hf', 'hb', 'lk', 'fa', 'ba', 'kf', 'kb']) if (o[k]) o[k][1] = -o[k][1];
  for (const k of ['hy', 'sw']) if (o[k] != null) o[k] = -o[k];
  return o;
}
const keyPose = (col, side) => DRAWINGS[col].shared || DRAWINGS[col][side];
const bump = (p, f) => { const o = clone(p); delete o.fx; f(o); return o; };

// [from, to]: blended in-betweens, in sheet order.
const IB_PAIRS = [
  ['prone', 'lunge'], ['lunge', 'C'], ['C', 'trim'], ['pump_tall', 'C'],
  ['bottom_lean', 'bottom_hold'], ['bottom_hold', 'pump_tall'], ['pump_tall', 'trim'],
  ['snap_whip', 'snap_pause'], ['snap_pause', 'C'],
  ['cutback_whip', 'wrap'], ['cutback_whip', 'cutback_pause'], ['cutback_pause', 'C'],
  ['carve_whip', 'carve_pause'], ['carve_pause', 'C'], ['C', 'pump_tall'],
  ['floater_climb', 'floater_flat'], ['floater_flat', 'C'], ['air_pop', 'air_tuck'], ['air_tuck', 'C'],
  ['wipe_top_stranded', 'wipe_top_separate'], ['wipe_top_separate', 'wipe_top_gone'],
  ['wipe_ww_bucked', 'wipe_ww_swallowed'], ['wipe_ww_swallowed', 'wipe_ww_popout'],
];
// Poses that replace the blend outright (taken from the reference rig's own timeline, or authored).
const REPLACE = {
  // The reference SNAP timeline already has these frames between the FS keys.
  'snap_whip__snap_pause': { FS: snapAt(6).pose },
  'snap_pause__C': { FS: SNAP[4][1] },
};
// Hand corrections applied on top of the blend: { id: { FS|BS|shared: { field: value } } }.
const FIX = {
  // The blend shows the whole body, head included, between a rider standing and one already under the foam: sink the
  // legs first so the in-between reads as going in, not as a third pose.
  'wipe_ww_bucked__wipe_ww_swallowed': { shared: { clip: -0.15 } },
  // The blend brings the whole rider back up between "swallowed" (head already under) and "pop-out" (board only).
  // Keep them under: the board and one arm, clipped at the foam line.
  'wipe_ww_swallowed__wipe_ww_popout': { shared: { show: ['board', 'armF'], clip: -0.1 } },
};
// Breathing drawings for held keys, and what follows the last frame of each wipeout.
const EXTRA = {
  'trim__breathe': (side) => bump(keyPose('trim', side), (p) => { p.P[2] -= 0.015; p.hf[2] -= 0.015; p.hb[2] -= 0.015; p.sp[0] += 0.03; }),
  'wrap__breathe': (side) => blend(keyPose('wrap', side), keyPose('cutback_pause', side), 0.25),
  'tube__breathe': (side) => bump(keyPose('tube', side), (p) => { p.P[2] -= 0.012; p.sp[0] += 0.04; p.hf[2] -= 0.01; }),
  'drag__breathe': (side) => bump(keyPose('drag', side), (p) => { p.P[2] -= 0.012; p.hb[0] -= 0.05; }),
  'wipe_top_gone__after': () => ({ ...WIPE_TOP_GONE, show: ['board'], clip: 0.12,
    board: { at: [0, 0, -0.05], th: 140, pi: -5, ro: 215 } }),
  'wipe_ww_popout__after': () => ({ ...WIPE_WW_POPOUT, clip: 0.05, board: { at: [0, 0, 0.05], th: -80, pi: 20, ro: 10 } }),
};
const SHARED_EXTRA = new Set(['wipe_top_gone__after', 'wipe_ww_popout__after']);

function addInbetween(from, to) {
  const id = `${from}__${to}`, A = DRAWINGS[from], B = DRAWINGS[to];
  const make = (side) => {
    const rep = REPLACE[id] && REPLACE[id][side];
    let a = keyPose(from, side), b = keyPose(to, side);
    if (side === 'FS' && A.shared && !B.shared) a = yFlip(a);
    const p = rep ? clone(rep) : blend(a, b, 0.5);
    delete p.fx;
    return Object.assign(p, (FIX[id] || {})[A.shared && B.shared ? 'shared' : side] || {});
  };
  DRAWINGS[id] = A.shared && B.shared
    ? { shared: make('FS'), src: `in-between ${from} > ${to}`, prov: ['shared'], kind: 'inbetween', from, to }
    : { FS: make('FS'), BS: make('BS'), src: `in-between ${from} > ${to}`, prov: ['FS', 'BS'], kind: 'inbetween', from, to };
}
for (const [from, to] of IB_PAIRS) addInbetween(from, to);
for (const [id, f] of Object.entries(EXTRA)) {
  const kind = id.endsWith('__breathe') ? 'breathe' : 'inbetween', from = id.split('__')[0];
  DRAWINGS[id] = SHARED_EXTRA.has(id)
    ? { shared: Object.assign(f(), (FIX[id] || {}).shared || {}), src: `authored: after ${from}`, prov: ['shared'], kind, from }
    : { FS: Object.assign(f('FS'), (FIX[id] || {}).FS || {}), BS: Object.assign(f('BS'), (FIX[id] || {}).BS || {}),
        src: `${kind} of ${from}`, prov: ['FS', 'BS'], kind, from };
}
export const IB_COLUMNS = [...IB_PAIRS.map(([a, b]) => `${a}__${b}`), ...Object.keys(EXTRA)];

// ---------- the lineup (decisions brief 4a): all authored here, provisional, shared by both rows ----------
// Seated, turning and paddling are seen from behind with the nose straight away from the camera (heading = the rig's
// camera azimuth). The paddle-out is the second camera, top-down: the board and body are tipped as one so the deck
// faces the rig's fixed camera (pitch = 90 degrees less its elevation); nothing in the rig changes.
const AWAY = 14.3;                 // rig AZ 0.25 rad in degrees: nose straight up the screen
const TOP_PITCH = 57.9;            // 90 - rig EL (0.56 rad)
const SIT = {
  th: AWAY + 18, pi: -4, ro: 0, P: [-0.06, 0, 0.09], hy: 90, sp: [0.08, 0, 1], sw: 90, st: 0,
  hf: [0.12, 0.17, 0.03], hb: [0.12, -0.17, 0.03], lk: [1, 0.1, 0.12],
  fa: [0.08, 0.24, -0.3], ba: [0.08, -0.24, -0.3], kf: [1, 0.4, 0], kb: [1, -0.4, 0], clip: 0.2,
};
// Mid-way round: the board side-on, sitting back on the tail, one hand sweeping the water, looking toward the shore.
const TURN = {
  th: AWAY + 95, pi: -12, ro: 6, P: [-0.16, 0, 0.09], hy: 90, sp: [-0.12, 0.05, 1], sw: 70, st: 0,
  hf: [-0.02, 0.32, -0.12], hb: [-0.02, -0.18, 0.02], lk: [-0.2, 1, 0.1],
  fa: [-0.02, 0.24, -0.3], ba: [-0.02, -0.24, -0.3], kf: [1, 0.4, 0], kb: [1, -0.4, 0], clip: 0.2,
};
// Three-quarters from behind: straight from behind the body hides the board and the strokes.
const PRONE_AWAY = { ...PRONE, th: AWAY + 45, P: [-0.14, 0, 0.1], lk: [1, 0, 0.4] };
// Arm strokes: one hand reaching ahead into the water while the other pulls back under the chest.
const PADDLE_A = { ...PRONE_AWAY, hf: [0.42, 0.21, -0.06], hb: [0.0, -0.2, -0.12] };
const PADDLE_B = { ...PRONE_AWAY, hf: [0.0, 0.2, -0.12], hb: [0.42, -0.21, -0.06] };
// Seen from above the legs reach past the tail, so the drawing is moved toward the nose (all of it: body and board)
// to keep the feet inside the cell.
const ahead = (p, dx) => {
  const o = clone(p);
  for (const k of ['P', 'hf', 'hb', 'fa', 'ba']) o[k][0] += dx;
  o.board = { at: [dx, 0, 0], th: o.th, pi: o.pi, ro: o.ro };
  return o;
};
const TOP_A = ahead({ ...PADDLE_A, th: AWAY, pi: TOP_PITCH, lk: [1, 0, 0.3] }, 0.14);
const TOP_B = ahead({ ...PADDLE_B, th: AWAY, pi: TOP_PITCH, lk: [1, 0, 0.3] }, 0.14);
const LINEUP_DRAWINGS = {
  sit:      { shared: SIT, src: 'authored: lineup, seated look-out from behind' },
  turn:     { shared: TURN, src: 'authored: lineup, turning round to the shore' },
  paddle_a: { shared: PADDLE_A, src: 'authored: lineup, prone paddle from behind, front arm reaching' },
  paddle_b: { shared: PADDLE_B, src: 'authored: lineup, prone paddle from behind, back arm reaching' },
  top_a:    { shared: TOP_A, src: 'authored: lineup, top-down paddle-out, front arm reaching' },
  top_b:    { shared: TOP_B, src: 'authored: lineup, top-down paddle-out, back arm reaching' },
};
// Lineup moves: like the riding set, every key is followed by an in-between (or a breathing drawing on a held key);
// `after` names the frame the last key leads into (a stroke loops back to the first).
const LINEUP_MOVES = {
  lineup_sit:        { opportunity: 16, frames: ['sit'], phases: ['hold'], held: 'sit' },
  lineup_turn:       { opportunity: 17, frames: ['turn'], phases: ['turn'], after: 'paddle_a' },
  lineup_paddle:     { opportunity: 18, frames: ['paddle_a', 'paddle_b'], phases: ['stroke', 'stroke'], after: 'paddle_a' },
  lineup_paddle_out: { opportunity: 19, frames: ['top_a', 'top_b'], phases: ['stroke', 'stroke'], after: 'top_a' },
};
for (const [id, d] of Object.entries(LINEUP_DRAWINGS)) DRAWINGS[id] = { ...d, prov: ['shared'], lineup: true };
const LINEUP_IB = {
  'sit__breathe': () => bump(SIT, (p) => { p.P[2] -= 0.012; p.sp[0] += 0.03; p.lk[1] = -0.05; }),
  'turn__paddle_a': () => ({ ...blend(TURN, PADDLE_A, 0.5), clip: 0.2 }),
  'paddle_a__paddle_b': () => blend(PADDLE_A, PADDLE_B, 0.5),
  'paddle_b__paddle_a': () => bump(blend(PADDLE_B, PADDLE_A, 0.5), (p) => { p.hf[2] += 0.08; p.hb[2] += 0.08; }),
  'top_a__top_b': () => blend(TOP_A, TOP_B, 0.5),
  'top_b__top_a': () => bump(blend(TOP_B, TOP_A, 0.5), (p) => { p.hf[2] += 0.08; p.hb[2] += 0.08; }),
};
for (const [id, f] of Object.entries(LINEUP_IB)) {
  const p = f(); delete p.fx;
  DRAWINGS[id] = { shared: p, src: `authored: lineup ${id.endsWith('__breathe') ? 'breathe' : 'in-between'}`, prov: ['shared'],
    kind: id.endsWith('__breathe') ? 'breathe' : 'inbetween', lineup: true };
}
export const LINEUP_COLUMNS = [...Object.keys(LINEUP_DRAWINGS), ...Object.keys(LINEUP_IB)];
// ---------- riding camera pull-in brief, Part B: steering, entry bridges, air spins, finish ----------
// All authored here and provisional. Appended after the lineup set, so no existing drawing moves on the sheet.
const lowered = (p, dz) => { p.P = [p.P[0], p.P[1], p.P[2] - dz]; return p; };
const spun = (p, deg) => { const o = clone(p); o.th += deg; return o; };
const finishTall = (base) => edit(base, { th: 0, pi: 0, ro: 0 });
const SMOOTH_DRAWINGS = {
  // Steering shows through drawings instead of rotating the sprite.
  steer_up:     { FS: lowered(edit(POSES.trimFS, { th: 30, ro: 10 }), 0.03), BS: lowered(edit(POSES.trimBS, { th: 30, ro: 10 }), 0.03),
    src: 'authored: trim with th 30, ro 10, hips 0.03 lower' },
  steer_down:   { FS: lowered(edit(POSES.trimFS, { th: -14, ro: -14 }), 0.02), BS: lowered(edit(POSES.trimBS, { th: -14, ro: -14 }), 0.02),
    src: 'authored: trim with th -14, ro -14, hips 0.02 lower' },
  // Board and body turn together: the tuck with the heading turned on.
  air_spin_90:  { FS: spun(keyPose('air_tuck', 'FS'), 90), BS: spun(keyPose('air_tuck', 'BS'), 90), src: 'authored: air_tuck with th + 90' },
  air_spin_180: { FS: spun(keyPose('air_tuck', 'FS'), 180), BS: spun(keyPose('air_tuck', 'BS'), 180), src: 'authored: air_tuck with th + 180' },
  air_spin_270: { FS: spun(keyPose('air_tuck', 'FS'), 270), BS: spun(keyPose('air_tuck', 'BS'), 270), src: 'authored: air_tuck with th + 270' },
  finish_tall:  { FS: finishTall(PUMP_TALL_FS), BS: finishTall(PUMP_TALL_BS), src: 'authored: pump_tall with th 0, pi 0, ro 0' },
  finish_claim: { FS: Object.assign(finishTall(PUMP_TALL_FS), { hf: [0.2, 0.05, 1.0] }), BS: Object.assign(finishTall(PUMP_TALL_BS), { hf: [0.2, 0.05, 1.0] }),
    src: 'authored: finish_tall with the front hand raised to [0.2, 0.05, 1.0]' },
};
for (const [id, d] of Object.entries(SMOOTH_DRAWINGS)) DRAWINGS[id] = { ...d, prov: ['FS', 'BS'] };
export const SMOOTH_KEY_COLUMNS = Object.keys(SMOOTH_DRAWINGS);
// Blended in-betweens: each new key from trim, the entry bridges from trim into every move's first key that had none,
// the spins in order, and the finish.
const SMOOTH_IB_PAIRS = [
  ['trim', 'steer_up'], ['trim', 'steer_down'],
  ['trim', 'snap_whip'], ['trim', 'cutback_whip'], ['trim', 'carve_whip'], ['trim', 'floater_climb'], ['trim', 'air_pop'],
  ['trim', 'pump_tall'], ['trim', 'drag'], ['trim', 'tube'], ['trim', 'bottom_lean'],
  ['air_tuck', 'air_spin_90'], ['air_spin_90', 'air_spin_180'], ['air_spin_180', 'air_spin_270'],
  ['trim', 'finish_tall'], ['finish_tall', 'finish_claim'], ['finish_claim', 'trim'],
];
for (const [from, to] of SMOOTH_IB_PAIRS) addInbetween(from, to);
// The last spin back to the tuck: a straight blend of th 288 and 18 would turn the long way round, so it is the tuck at
// three-quarters plus an eighth.
DRAWINGS.air_spin_270__air_tuck = { FS: spun(keyPose('air_tuck', 'FS'), 315), BS: spun(keyPose('air_tuck', 'BS'), 315),
  src: 'in-between air_spin_270 > air_tuck (air_tuck with th + 315)', prov: ['FS', 'BS'], kind: 'inbetween', from: 'air_spin_270', to: 'air_tuck' };
const SMOOTH_BREATHE = {
  'steer_up__breathe': (side) => bump(keyPose('steer_up', side), (p) => { p.P[2] -= 0.015; p.hf[2] -= 0.015; p.hb[2] -= 0.015; p.sp[0] += 0.03; }),
  'steer_down__breathe': (side) => bump(keyPose('steer_down', side), (p) => { p.P[2] -= 0.015; p.hf[2] -= 0.015; p.hb[2] -= 0.015; p.sp[0] += 0.03; }),
};
for (const [id, f] of Object.entries(SMOOTH_BREATHE)) {
  DRAWINGS[id] = { FS: f('FS'), BS: f('BS'), src: `breathe of ${id.split('__')[0]} (as trim's)`, prov: ['FS', 'BS'], kind: 'breathe', from: id.split('__')[0] };
}
export const SMOOTH_IB_COLUMNS = [...SMOOTH_IB_PAIRS.map(([a, b]) => `${a}__${b}`), 'air_spin_270__air_tuck', ...Object.keys(SMOOTH_BREATHE)];
const SMOOTH_MOVES = {
  steer:    { opportunity: 20, frames: ['steer_up', 'steer_down'], phases: ['trim', 'trim'], held: ['steer_up', 'steer_down'] },
  air_spin: { opportunity: 21, frames: ['air_spin_90', 'air_spin_180', 'air_spin_270'], phases: ['swing', 'swing', 'swing'], after: 'air_tuck' },
  finish:   { opportunity: 22, frames: ['finish_tall', 'finish_claim'], phases: ['fall', 'hold'] },
};
// A move's first key -> the in-between that leads into it from trim (moves that had none).
export const BRIDGES = {
  snap_whip: 'trim__snap_whip', cutback_whip: 'trim__cutback_whip', carve_whip: 'trim__carve_whip',
  floater_climb: 'trim__floater_climb', air_pop: 'trim__air_pop', pump_tall: 'trim__pump_tall', drag: 'trim__drag',
  tube: 'trim__tube', bottom_lean: 'trim__bottom_lean',
};

// ---------- sprint A, the barrel camera (owner decisions 2026-12-05) ----------
// Seen from the barrel camera, behind and a little below the rider looking down the line. The rig's camera is fixed,
// so (as with the lineup's top-down paddle-out) the rider and board are tipped as one: pitched nose-down by TC_PITCH
// reads as the lower camera. Heading TC_TH is straight away from the camera (AWAY) less 15 degrees: the nose points
// toward the lower part of the wave (decision 14). On a left the wall is screen-left. Backside holds the rail grab
// (decision 13): low crouch, back knee dropped, trailing hand on the outside (toe) rail, lead arm toward the wall; it
// lets go for the exit. All authored here, provisional, not yet seen by the owner.
const TC_PITCH = -16, TC_TH = AWAY - 15;
const tc = (p, x = {}) => Object.assign(noFx(p), { th: TC_TH, pi: TC_PITCH, ro: -10 }, x);
const TC_HOLD_FS = tc(POSES.barrelFS, { P: [-0.04, 0.07, 0.22], sp: [0.5, 0.15, 0.8], hf: [0.46, 0.1, 0.34], hb: [-0.18, -0.16, 0.08], lk: [1, 0.05, 0.12] });
const TC_HOLD_BS = tc(POSES.barrelBS, { P: [-0.02, 0.03, 0.18], sp: [0.55, 0.2, 0.75], hf: [0.3, -0.34, 0.36], hb: [0.0, 0.14, 0.03], lk: [1, -0.15, 0.12], kb: [-0.2, 0.4, -1] });
const TUBECAM_DRAWINGS = {
  tubecam_enter: { FS: tc(POSES.trimFS, { P: [-0.03, 0.06, 0.3], sp: [0.3, 0.14, 0.92], hf: [0.42, 0.22, 0.48], hb: [-0.26, 0.05, 0.3], lk: [1, 0.1, 0.25] }),
                   BS: tc(POSES.trimBS, { P: [-0.02, 0.0, 0.27], sp: [0.35, 0.12, 0.9], hf: [0.36, -0.26, 0.48], hb: [-0.08, 0.16, 0.16], lk: [1, -0.1, 0.25], kb: [-0.25, 0.6, -0.4] }),
                   src: 'authored: dropping into the crouch as the lip comes over' },
  tubecam_hold:  { FS: TC_HOLD_FS, BS: TC_HOLD_BS, src: 'authored: crouch, eyes and lead arm at the exit (BS rail grab)' },
  tubecam_high:  { FS: tc(TC_HOLD_FS, { th: TC_TH + 8, ro: -24, sp: [0.45, 0.32, 0.8], hf: [0.42, 0.3, 0.3], P: [-0.04, 0.1, 0.22] }),
                   BS: tc(TC_HOLD_BS, { th: TC_TH + 8, ro: -24, sp: [0.5, 0.02, 0.8], hf: [0.24, -0.42, 0.3], P: [-0.03, -0.02, 0.18] }),
                   src: 'authored: hold leaning toward the wall (screen left)' },
  tubecam_low:   { FS: tc(TC_HOLD_FS, { th: TC_TH - 9, ro: 6, sp: [0.5, -0.04, 0.82], hf: [0.48, -0.06, 0.4], P: [-0.04, 0.03, 0.23] }),
                   BS: tc(TC_HOLD_BS, { th: TC_TH - 9, ro: 6, sp: [0.55, 0.32, 0.75], hf: [0.36, -0.2, 0.42], P: [-0.02, 0.07, 0.19] }),
                   src: 'authored: hold leaning toward the open side (screen right)' },
  tubecam_exit:  { FS: tc(POSES.trimFS, { th: TC_TH + 4, P: [-0.02, 0.05, 0.4], sp: [0.06, 0.1, 1], hf: [0.5, 0.25, 0.75], hb: [-0.32, 0.25, 0.5], lk: [1, 0.2, 0.2] }),
                   BS: tc(POSES.trimBS, { th: TC_TH + 4, P: [-0.02, -0.04, 0.4], sp: [0.08, 0.04, 1], hf: [0.45, -0.2, 0.75], hb: [-0.3, 0.2, 0.52], lk: [1, -0.2, 0.2] }),
                   src: 'authored: standing tall out of the spit (BS lets go of the rail)' },
  tubecam_fall_high: { FS: tc(WIPE_TOP_STRANDED, { th: TC_TH + 40, pi: 25, ro: -45, hf: [0.2, 0.45, 0.85], hb: [-0.3, -0.3, 0.8] }),
                       BS: tc(WIPE_TOP_STRANDED, { th: TC_TH + 40, pi: 25, ro: -45, hf: [0.2, -0.45, 0.85], hb: [-0.3, 0.3, 0.8] }),
                       src: 'authored: carried up the wall and thrown over with the lip' },
  tubecam_fall_low:  { FS: tc(TC_HOLD_FS, { P: [0.02, 0.05, 0.13], sp: [0.85, 0.1, 0.35], hf: [0.45, 0.12, 0.62], hb: [0.3, -0.1, 0.62], lk: [1, 0, -0.4], ro: 15 }),
                       BS: tc(TC_HOLD_BS, { P: [0.02, 0.0, 0.13], sp: [0.85, 0.1, 0.35], hf: [0.45, -0.12, 0.62], hb: [0.3, 0.1, 0.62], lk: [1, 0, -0.4], ro: 15 }),
                       src: 'authored: the lip lands on the rider, flattened, arms over the head' },
  tubecam_fall_foam: { FS: tc(WIPE_WW_BUCKED, { th: TC_TH - 10, pi: TC_PITCH - 22, ro: 0 }),
                       BS: tc(WIPE_WW_BUCKED, { th: TC_TH - 10, pi: TC_PITCH - 22, ro: 0, hf: [0.32, -0.12, 0.72], hb: [0.18, 0.14, 0.75] }),
                       src: 'authored: the foam ball takes the board from behind, tail kicked up' },
};
for (const [id, d] of Object.entries(TUBECAM_DRAWINGS)) DRAWINGS[id] = { ...d, prov: ['FS', 'BS'], video: ['FS', 'BS'] };
export const TUBECAM_KEY_COLUMNS = Object.keys(TUBECAM_DRAWINGS);
const TUBECAM_IB_PAIRS = [
  ['trim', 'tubecam_enter'], ['tubecam_enter', 'tubecam_hold'], ['tubecam_hold', 'tubecam_high'], ['tubecam_hold', 'tubecam_low'],
  ['tubecam_hold', 'tubecam_exit'], ['tubecam_exit', 'trim'],
];
for (const [from, to] of TUBECAM_IB_PAIRS) addInbetween(from, to);
const TUBECAM_EXTRA = {
  'tubecam_hold__breathe': (side) => bump(keyPose('tubecam_hold', side), (p) => { p.P[2] -= 0.012; p.sp[0] += 0.04; p.hf[2] -= 0.015; }),
  'tubecam_high__breathe': (side) => bump(keyPose('tubecam_high', side), (p) => { p.P[2] -= 0.012; p.sp[0] += 0.04; }),
  'tubecam_low__breathe': (side) => bump(keyPose('tubecam_low', side), (p) => { p.P[2] -= 0.012; p.sp[0] += 0.04; }),
  // Each fall goes on a step further before the white-water wipeout takes over.
  'tubecam_fall_high__after': (side) => bump(keyPose('tubecam_fall_high', side), (p) => { p.P[2] += 0.06; p.ro -= 25; p.pi += 15; }),
  'tubecam_fall_low__after': (side) => Object.assign(bump(keyPose('tubecam_fall_low', side), (p) => { p.P[2] -= 0.04; }), { clip: -0.05 }),
  'tubecam_fall_foam__after': (side) => bump(keyPose('tubecam_fall_foam', side), (p) => { p.pi -= 18; p.sp[0] += 0.1; }),
};
for (const [id, f] of Object.entries(TUBECAM_EXTRA)) {
  const kind = id.endsWith('__breathe') ? 'breathe' : 'inbetween', from = id.split('__')[0];
  DRAWINGS[id] = { FS: f('FS'), BS: f('BS'), src: `${kind} of ${from}`, prov: ['FS', 'BS'], kind, from };
}
export const TUBECAM_IB_COLUMNS = [...TUBECAM_IB_PAIRS.map(([a, b]) => `${a}__${b}`), ...Object.keys(TUBECAM_EXTRA)];
// One held move per line (hold, high, low) so a high-to-low change goes through the hold; exit and the three falls.
// The falls are wipeout moves: they start from anything, and the white-water wipeout follows them in the game.
const TUBECAM_MOVES = {
  tube_cam:       { opportunity: 23, frames: ['tubecam_enter', 'tubecam_hold'], phases: ['regather', 'hold'], held: 'tubecam_hold' },
  tube_cam_high:  { opportunity: 24, frames: ['tubecam_high'], phases: ['hold'], held: 'tubecam_high' },
  tube_cam_low:   { opportunity: 25, frames: ['tubecam_low'], phases: ['hold'], held: 'tubecam_low' },
  tube_cam_exit:  { opportunity: 26, frames: ['tubecam_exit'], phases: ['boost'] },
  wipeout_tube_high: { opportunity: 27, frames: ['tubecam_fall_high'], phases: ['fall'] },
  wipeout_tube_low:  { opportunity: 28, frames: ['tubecam_fall_low'], phases: ['fall'] },
  wipeout_tube_foam: { opportunity: 29, frames: ['tubecam_fall_foam'], phases: ['fall'] },
};
BRIDGES.tubecam_enter = 'trim__tubecam_enter';

// ---------- trick library (data/trick_library.json): every trick that had no animation ----------
// Authored 2026-12-07 for the owner's "take care of the animations". All provisional, all FS and BS (shared where a
// rider is off the board). Each trick is a move with the trick's id; moves reuse approved keys wherever the real
// manoeuvre shares a phase with one (a layback starts as a snap, a foam rebound goes through the wrap). New keys only
// where the body does something no existing drawing shows. Wall side: +Y for FS (toes to the wall), -Y for BS.
const TK = {};
const side2 = (f, src) => ({ FS: f('FS', 1), BS: f('BS', -1), src });
const from = (col, side, ch) => Object.assign(noFx(keyPose(col, side)), ch);
const C_TH = (side) => keyPose('C', side).th;
// bottom turns and top turns
TK.pbt_hold = side2((s, W) => from('bottom_hold', s, { th: 40, ro: 34, P: [-0.03, 0.04 * W, 0.25], sp: [0.3, 0.12 * W, 0.95],
  hf: [0.45, 0.35 * W, 0.6], hb: [-0.15, 0.42 * W, 0.02], lk: [0.6, 0.6 * W, 0.5] }), 'authored: bottom turn buried on the rail, trailing hand in the water');
TK.layback = side2((s, W) => from('snap_pause', s, { th: 95, pi: 30, ro: -45, P: [0, -0.1 * W, 0.2], sp: [-0.35, -0.3 * W, 0.88],
  hf: [0.35, 0.2 * W, 0.8], hb: [-0.4, -0.35 * W, 0.0], lk: [0.4, 0.6 * W, 0.3] }), 'authored: thrown back onto the heels, back hand on the water');
TK.tailslide = side2((s, W) => from('snap_pause', s, { th: keyPose('snap_pause', s).th + 45, pi: 5, ro: -5, P: [0, 0, 0.34],
  sp: [0.12, 0, 1], hf: [0.42, 0.3, 0.55], hb: [-0.42, -0.25, 0.55], lk: [0.6, 0.5 * W, 0] }), 'authored: fins free, board sideways, arms wide');
TK.blowtail = side2((s, W) => from('snap_pause', s, { th: keyPose('snap_pause', s).th + 35, pi: -6, ro: -48, P: [0, 0, 0.26],
  sp: [0.35, 0, 0.9], hf: [0.42, 0.1 * W, 0.35], hb: [0.05, -0.2 * W, 0.25], lk: [0.5, 0.7 * W, 0] }), 'authored: tail blown out over the lip, compressed');
TK.gouge = side2((s, W) => from('carve_pause', s, { th: -70, ro: -46, P: [0, keyPose('carve_pause', s).P[1], 0.28],
  hb: [-0.32, keyPose('carve_pause', s).hb[1], 0.72] }), 'authored: gun gouge, rail buried, back arm high');
TK.massive_carve = side2((s, W) => { const b = keyPose('carve_pause', s); return from('carve_pause', s, { th: -80, ro: -52, P: [0, b.P[1] * 1.2, 0.24],
  sp: [0.25, b.sp[1] * 1.3, 0.8], hf: [0.5, b.hf[1], 0.04], hb: [-0.35, b.hb[1], 0.65] }); }, 'authored: max carve, front hand dragging the face');
// cutbacks and carves
TK.foam_rebound = side2((s, W) => from('wrap', s, { th: -165, pi: 14, ro: -30, P: [0, 0, 0.28], sp: [0.3, 0, 0.92],
  hf: [0.3, -0.3 * W, 0.7], hb: [-0.35, 0.3 * W, 0.7], lk: [0.6, -0.5 * W, 0.4] }), 'authored: climbing the foam, arms up to rebound');
TK.down_carve = side2((s, W) => from('bottom_hold', s, { th: -30, pi: -10, ro: 18, P: [0, 0.04 * W, 0.27], sp: [0.3, 0.3 * W, 0.9],
  hf: [0.5, 0.35 * W, 0.2], hb: [-0.2, 0.45 * W, 0.4], lk: [0.7, 0.5 * W, -0.3] }), 'authored: carving down the face on the inside rail');
TK.mr_wrap = side2((s) => { const p = blend(keyPose('wrap', s), keyPose('carve_pause', s), 0.4); p.P = [p.P[0], p.P[1], p.P[2] + 0.03]; return p; },
  'authored: midlength roundhouse, longer and taller than the shortboard wrap');
TK.c360_slide = side2((s) => Object.assign(clone(keyPose('wrap', s)), { th: -210, pi: 0, ro: -10 }), 'authored: 360 carve, past the wrap, fins letting go');
TK.c360_back = side2((s) => Object.assign(clone(keyPose('wrap', s)), { th: -290, pi: 0, ro: -5, P: [0, 0, 0.3] }), 'authored: 360 carve, fins first, coming round');
// airs
TK.grab = side2((s, W) => from('air_tuck', s, { hf: [0.05, 0.13 * W, 0.08], hb: [-0.4, -0.2 * W, 0.5], lift: 0.6 }), 'authored: tucked, front hand on the rail');
TK.oop_90 = side2((s) => spun(keyPose('air_tuck', s), -90), 'authored: air_tuck with th - 90 (alley-oop direction)');
TK.oop_180 = side2((s) => spun(keyPose('air_tuck', s), -180), 'authored: air_tuck with th - 180');
TK.reverse_land = side2((s) => Object.assign(spun(keyPose('C', s), 180), { P: [0, keyPose('C', s).P[1], 0.27], pi: 0 }), 'authored: landed fins first, absorbing');
TK.sketchy_land = side2((s, W) => from('C', s, { ro: 12, P: [0, 0.06 * W, 0.22], sp: [0.45, 0.2 * W, 0.85], hf: [0.55, 0.45 * W, 0.75],
  hb: [-0.45, -0.4 * W, 0.7], lk: [0.8, 0, -0.3] }), 'authored: landed off balance, arms flung');
TK.sketchy_wobble = side2((s, W) => from('C', s, { ro: -18, P: [0, -0.04 * W, 0.26], sp: [0.3, -0.25 * W, 0.9], hf: [0.35, -0.35 * W, 0.85],
  hb: [-0.3, 0.45 * W, 0.4], lk: [0.9, 0, -0.1] }), 'authored: wobble the other way before catching it');
// tubes
TK.tube_spit = side2((s, W) => from('tubecam_hold', s, { P: [-0.03, keyPose('tubecam_hold', s).P[1], 0.17], sp: [0.62, 0.1 * W, 0.7],
  hf: [0.3, 0.1 * W, 0.22], hb: [0, -0.1 * W, 0.08], lk: [1, 0, 0.1] }), 'authored: deepest crouch as the spit blows past');
TK.tube_stall = side2((s, W) => from('tube', s, { pi: 8, P: [-0.06, keyPose('tube', s).P[1], 0.2], hb: [-0.15, 0.48 * W, -0.02] }), 'authored: tail weighted, trailing hand in the wall to slow');
// style, exits, gun
TK.soul_arch = side2((s, W) => from('trim', s, { P: [0.02, 0, 0.44], sp: [-0.22, 0, 0.98], hf: [-0.1, 0.25, 0.3], hb: [-0.3, -0.2, 0.3],
  lk: [1, 0, 0.35] }), 'authored: chest out, hips forward, hands low behind');
TK.kick_pivot = side2((s, W) => from('trim', s, { th: 70, pi: 50, ro: -10, P: [0.05, 0, 0.36], sp: [0.1, 0, 1], hf: [0.5, 0, 0.7],
  hb: [-0.3, 0, 0.6], lk: [0.5, 0.5 * W, 0.4] }), 'authored: stepping back, pivoting up the face to leave the wave');
TK.kick_over = side2((s, W) => from('trim', s, { th: 100, pi: 20, ro: 0, P: [0, 0, 0.42], sp: [0, 0, 1], hf: [0.3, 0.2, 0.75],
  hb: [-0.3, -0.2, 0.75], lk: [0.3, 0.7 * W, 0.3], board: { at: [0.05, 0, -0.06], th: 120, pi: 65, ro: -35 } }), 'authored: over the back, board kicked up and away');
TK.late_drop = side2((s, W) => from('C', s, { th: -25, pi: -32, ro: 0, P: [0, 0, 0.27], sp: [0.35, 0, 0.93], hf: [0.4, 0.3 * W, 0.55],
  hb: [-0.3, -0.3 * W, 0.55], lk: [0.9, 0.2 * W, -0.3], lift: 0.12 }), 'authored: free-falling the late drop, nose down');
TK.straighten = side2((s, W) => from('trim', s, { th: -75, pi: 0, ro: 0, P: [-0.02, 0, 0.26], sp: [0.45, 0, 0.88], hf: [0.3, 0.15, 0.25],
  hb: [-0.05, -0.15, 0.2], lk: [1, -0.4 * W, 0.1] }), 'authored: pointed at the beach, low, hands by the rails');
// longboard footwork (on the rider's board; the longboard class renders a longer deck)
TK.cs_a = side2((s, W) => from('trim', s, { th: 8, pi: -4, ro: 0, P: [0.05, 0, 0.42], fa: [0.12, 0.03, 0.035], ba: [0.18, -0.02, 0.1],
  sp: [0.05, 0, 1], hf: [0.3, 0.25, 0.55], hb: [-0.2, -0.2, 0.55], lk: [1, 0.2 * W, 0.1] }), 'authored: cross-step, back foot crossing over');
TK.cs_b = side2((s, W) => from('trim', s, { th: 8, pi: -4, ro: 0, P: [0.22, 0, 0.42], fa: [0.34, 0.03, 0.035], ba: [0.2, -0.03, 0.035],
  sp: [0.05, 0, 1], hf: [0.42, 0.25, 0.5], hb: [-0.05, -0.25, 0.5], lk: [1, 0.2 * W, 0.1] }), 'authored: cross-step, feet together up the board');
TK.hang_five = side2((s, W) => from('trim', s, { th: 6, pi: -3, ro: 0, P: [0.3, 0, 0.42], fa: [0.5, 0.02, 0.035], ba: [0.18, -0.03, 0.035],
  sp: [0.02, 0, 1], hf: [0.4, 0.25, 0.5], hb: [0.05, -0.3, 0.45], lk: [1, 0.1 * W, 0.1] }), 'authored: front toes over the nose');
TK.hang_ten = side2((s, W) => from('trim', s, { th: 6, pi: -4, ro: 0, P: [0.42, 0, 0.43], fa: [0.5, 0.05, 0.035], ba: [0.48, -0.06, 0.035],
  sp: [-0.08, 0, 1], hf: [0.25, 0.2, 0.32], hb: [0.2, -0.22, 0.32], lk: [1, 0, 0.15] }), 'authored: both feet on the nose, slight arch');
TK.cheater_five = side2((s, W) => from('trim', s, { th: 6, pi: -3, ro: 0, P: [0.25, 0, 0.27], fa: [0.42, 0.03, 0.035], ba: [0.05, -0.03, 0.035],
  sp: [0.35, 0, 0.94], hf: [0.5, 0.2, 0.35], hb: [0.05, -0.25, 0.3], lk: [1, 0.1 * W, 0] }), 'authored: crouched forward, front foot at the nose');
TK.dk_set = side2((s, W) => from('trim', s, { th: -20, ro: -10, P: [-0.02, 0, 0.34], sw: -50 }), 'authored: twisting into the drop-knee');
TK.drop_knee = side2((s, W) => from('trim', s, { th: -60, ro: -25, P: [-0.05, 0, 0.2], kb: [-0.4, 0, -1], ba: [-0.3, -0.02, 0.035],
  sp: [0.3, -0.1 * W, 0.92], hf: [0.45, -0.3 * W, 0.45], hb: [-0.35, 0.2 * W, 0.5], lk: [0.7, -0.5 * W, 0] }), 'authored: back knee down to the deck, turning');
TK.tp_step = side2((s, W) => from('trim', s, { th: 15, pi: 22, P: [-0.18, 0, 0.36], ba: [-0.42, 0, 0.035], hf: [0.4, 0.2, 0.7],
  hb: [-0.4, -0.2, 0.65] }), 'authored: stepped back on the tail, nose lifting');
TK.tail_pivot = side2((s, W) => from('trim', s, { th: -55, pi: 28, ro: -10, P: [-0.18, 0, 0.34], ba: [-0.42, 0, 0.035],
  hf: [0.45, -0.3 * W, 0.6], hb: [-0.4, 0.2 * W, 0.6], lk: [0.6, -0.6 * W, 0] }), 'authored: pivoting the nose round on the tail');
TK.kick_gone = side2((s, W) => Object.assign(clone(TK.kick_over[s]), { P: [0, 0, 0.3], clip: 0.32 }), 'authored: sinking behind the back of the wave');
// wipeouts
TK.bail_dive = { shared: { th: 0, pi: 0, ro: 0, P: [0.3, 0, 0.5], hy: 0, sp: [0.85, 0, 0.5], sw: 0, st: 0, hf: [0.85, 0.1, 0.5],
  hb: [0.8, -0.1, 0.5], lk: [1, 0, -0.2], fa: [0.05, 0.05, 0.3], ba: [-0.08, -0.05, 0.36], board: { at: [-0.25, 0, 0], th: 20, pi: 15, ro: -20 } },
  src: 'authored: diving off the board, board left behind' };
for (const [id, d] of Object.entries(TK)) DRAWINGS[id] = { ...d, prov: d.shared ? ['shared'] : ['FS', 'BS'], video: d.shared ? ['shared'] : ['FS', 'BS'] };
export const TRICK_KEY_COLUMNS = Object.keys(TK);

// moves: trick id -> frames and phases. Built from approved keys plus the new ones above.
const TRICK_MOVES = {
  power_bottom_turn: { frames: ['bottom_lean', 'pbt_hold', 'pump_tall'], phases: ['swing', 'regather', 'boost'] },
  layback_hack:      { frames: ['snap_whip', 'layback', 'C'], phases: ['swing', 'regather', 'boost'] },
  tail_slide:        { frames: ['snap_whip', 'tailslide', 'C'], phases: ['swing', 'regather', 'boost'] },
  blowtail:          { frames: ['snap_whip', 'blowtail', 'C'], phases: ['swing', 'regather', 'boost'] },
  power_gouge:       { frames: ['carve_whip', 'gouge', 'C'], phases: ['swing', 'regather', 'boost'] },
  massive_carve:     { frames: ['carve_whip', 'massive_carve', 'carve_pause', 'C'], phases: ['swing', 'hold', 'regather', 'boost'] },
  foam_rebound:      { frames: ['cutback_whip', 'wrap', 'foam_rebound', 'C'], phases: ['swing', 'swing', 'regather', 'boost'] },
  down_carve:        { frames: ['carve_whip', 'down_carve', 'C'], phases: ['swing', 'regather', 'boost'] },
  carve_360:         { frames: ['carve_whip', 'carve_pause', 'wrap', 'c360_slide', 'c360_back', 'C'], phases: ['swing', 'swing', 'swing', 'swing', 'regather', 'boost'] },
  mid_roundhouse:    { frames: ['cutback_whip', 'mr_wrap', 'cutback_pause', 'C'], phases: ['swing', 'hold', 'regather', 'boost'] },
  grab_air:          { frames: ['air_pop', 'grab', 'C'], phases: ['swing', 'regather', 'boost'] },
  air_reverse:       { frames: ['air_pop', 'air_spin_90', 'air_spin_180', 'reverse_land', 'C'], phases: ['swing', 'swing', 'swing', 'regather', 'boost'] },
  alley_oop:         { frames: ['air_pop', 'oop_90', 'oop_180', 'reverse_land', 'C'], phases: ['swing', 'swing', 'swing', 'regather', 'boost'] },
  full_rotation:     { frames: ['air_pop', 'air_spin_90', 'air_spin_180', 'air_spin_270', 'air_tuck', 'C'], phases: ['swing', 'swing', 'swing', 'swing', 'regather', 'boost'] },
  sketchy_landing:   { frames: ['sketchy_land', 'sketchy_wobble', 'C'], phases: ['fall', 'regather', 'boost'] },
  deep_tube_spit:    { frames: ['tubecam_enter', 'tubecam_hold', 'tube_spit', 'tubecam_exit'], phases: ['regather', 'hold', 'hold', 'boost'] },
  tube_stall:        { frames: ['tube_stall'], phases: ['hold'], held: 'tube_stall' },
  soul_arch:         { frames: ['soul_arch'], phases: ['hold'], held: 'soul_arch' },
  kick_out:          { frames: ['kick_pivot', 'kick_over', 'kick_gone'], phases: ['swing', 'fall', 'gone'], end: true },
  late_drop:         { frames: ['prone', 'lunge', 'late_drop', 'C'], phases: ['paddle', 'regather', 'fall', 'boost'] },
  straighten_out:    { frames: ['straighten'], phases: ['hold'], held: 'straighten' },
  bail:              { frames: ['bail_dive', 'wipe_ww_swallowed', 'wipe_ww_popout'], phases: ['fall', 'fall', 'gone'] },
  cross_step:        { frames: ['cs_a', 'cs_b'], phases: ['trim', 'trim'], after: 'hang_five' },
  hang_five:         { frames: ['hang_five'], phases: ['hold'], held: 'hang_five' },
  hang_ten:          { frames: ['hang_ten'], phases: ['hold'], held: 'hang_ten' },
  cheater_five:      { frames: ['cheater_five'], phases: ['hold'], held: 'cheater_five' },
  drop_knee:         { frames: ['dk_set', 'drop_knee', 'pump_tall'], phases: ['swing', 'regather', 'boost'] },
  tail_pivot:        { frames: ['tp_step', 'tail_pivot', 'C'], phases: ['swing', 'regather', 'boost'] },
};
// in-betweens: every consecutive pair that has none yet, the entry bridge from trim, and breathing for held keys
const TRICK_IB = [];
const needIB = (a, b) => { if (!DRAWINGS[`${a}__${b}`]) { addInbetween(a, b); TRICK_IB.push(`${a}__${b}`); } };
for (const [id, mv] of Object.entries(TRICK_MOVES)) {
  mv.opportunity = 100 + Object.keys(TRICK_MOVES).indexOf(id);
  const held = [].concat(mv.held || []);
  mv.frames.forEach((f, i) => {
    const next = mv.frames[i + 1] || mv.after || 'trim';
    if (held.includes(f)) {
      const b = `${f}__breathe`;
      if (!DRAWINGS[b]) { const d = DRAWINGS[f]; const br = (p) => bump(p, (q) => { q.P[2] -= 0.013; q.sp[0] += 0.03; if (q.hf) q.hf[2] -= 0.012; });
        DRAWINGS[b] = { FS: br(d.FS), BS: br(d.BS), src: `breathe of ${f}`, prov: ['FS', 'BS'], kind: 'breathe', from: f }; TRICK_IB.push(b); }
    } else if (mv.end && i === mv.frames.length - 1) {
      const a = `${f}__after`;
      if (!DRAWINGS[a]) { DRAWINGS[a] = { FS: Object.assign(clone(DRAWINGS[f].FS), { clip: 0.45 }), BS: Object.assign(clone(DRAWINGS[f].BS), { clip: 0.45 }),
        src: `authored: after ${f}`, prov: ['FS', 'BS'], kind: 'inbetween', from: f }; TRICK_IB.push(a); }
    } else needIB(f, next);
  });
  const first = mv.frames[0];
  if (first !== 'trim' && !DRAWINGS[first].shared && !BRIDGES[first] && !['prone', 'C'].includes(first)) { needIB('trim', first); BRIDGES[first] = `trim__${first}`; }
  if (DRAWINGS[first].shared && first !== 'prone' && !BRIDGES[first]) { needIB('trim', first); BRIDGES[first] = `trim__${first}`; }
}
// the 360 carve keeps turning the same way out of its last key (a plain blend would unwind it)
for (const s of SIDES) DRAWINGS.c360_back__C[s].th = (keyPose('c360_back', s).th + C_TH(s) - 360) / 2;
export const TRICK_IB_COLUMNS = TRICK_IB.filter((c) => DRAWINGS[c]);

// Appended after every riding column, so no riding drawing moves on the sheet.
export const COLUMNS = [...KEY_COLUMNS, ...IB_COLUMNS, ...LINEUP_COLUMNS, ...SMOOTH_KEY_COLUMNS, ...SMOOTH_IB_COLUMNS,
  ...TUBECAM_KEY_COLUMNS, ...TUBECAM_IB_COLUMNS, ...TRICK_KEY_COLUMNS, ...TRICK_IB_COLUMNS];
export const FIXED = FIX;

// Moves with every frame in order. kinds: 'key' (the drawings the owner reviewed), 'inbetween' (after a key, leading
// into the next frame; after a move's last key it leads into trim), 'breathe' (alternates with a held key).
// The game can play keys only (filter kinds === 'key') or all frames.
// A move may hold more than one key (steer: up and down); `held` names the first, `alsoHeld` the rest.
export const MOVES = Object.fromEntries(Object.entries({ ...KEY_MOVES, ...LINEUP_MOVES, ...SMOOTH_MOVES, ...TUBECAM_MOVES, ...TRICK_MOVES }).map(([id, mv]) => {
  const frames = [], kinds = [], phases = [], heldKeys = [].concat(mv.held || []);
  mv.frames.forEach((f, i) => {
    const next = mv.frames[i + 1] || mv.after || 'trim';
    const ib = heldKeys.includes(f) ? `${f}__breathe` : DRAWINGS[`${f}__${next}`] ? `${f}__${next}` : `${f}__after`;
    if (!DRAWINGS[ib]) throw new Error(`${id}: no in-between after ${f} (${ib})`);
    frames.push(f, ib); kinds.push('key', DRAWINGS[ib].kind); phases.push(mv.phases[i], mv.phases[i]);
  });
  const out = { opportunity: mv.opportunity, frames, kinds, phases };
  const loop = (k) => ({ key: k, loop: [k, `${k}__breathe`] });
  if (heldKeys.length) out.held = loop(heldKeys[0]);
  if (heldKeys.length > 1) out.alsoHeld = heldKeys.slice(1).map(loop);
  const shared = frames.filter((f) => DRAWINGS[f].shared);
  if (shared.length) out.shared = shared;
  return [id, out];
}));

export const poseFor = (col, side) => DRAWINGS[col].shared || DRAWINGS[col][side];
// Shared drawings are rendered regular (goofy 0) and copied into both rows.
export const renderOpts = (col, side) => ({ goofy: DRAWINGS[col].shared ? 0 : side === 'FS' ? 1 : 0, noFx: 1, noShadow: 1 });

// manifest "provisional": per side, every column whose drawing in that row was authored here.
export const PROVISIONAL = Object.fromEntries(SIDES.map((s) => [s,
  COLUMNS.filter((c) => (DRAWINGS[c].prov || []).some((x) => x === s || x === 'shared'))]));
export const NEEDS_VIDEO = Object.fromEntries(SIDES.map((s) => [s,
  COLUMNS.filter((c) => (DRAWINGS[c].video || []).some((x) => x === s || x === 'shared'))]));
