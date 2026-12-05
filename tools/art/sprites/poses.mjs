// The move table from briefs/sprite-pipeline-brief.md, section 5.
// Every pose is authored on a LEFT-hand wave. FS = frontside pose rendered goofy; BS = backside pose rendered regular.
// Rights are the lefts mirrored at run time. Never make a BS pose by mirroring an FS pose.
import { POSES, SNAP, mixPose } from './rig.mjs';

const clone = (p) => JSON.parse(JSON.stringify(p));

// C, backside: authored (provisional). trimBS, hips lowered, spine tipped forward, both hands lower and forward.
const C_BS = (() => {
  const p = clone(POSES.trimBS);
  p.P = [p.P[0], p.P[1], 0.28];        // hips down from 0.39
  p.sp = [0.25, p.sp[1], p.sp[2]];      // spine tipped forward (was 0.08)
  p.hf = [0.46, -0.05, 0.38];           // front hand: was [0.40, -0.05, 0.52]
  p.hb = [-0.20, 0.12, 0.32];           // back hand:  was [-0.30, 0.12, 0.45]
  delete p.fx;
  return p;
})();

// Snap whip, backside: authored (provisional). Between bottomBS and topBS, board near vertical, lead arm up toward the lip.
const SNAP_WHIP_BS = (() => {
  const p = mixPose(POSES.bottomBS, POSES.topBS, 0.5);
  p.th = 80;
  p.pi = 48;
  p.hf = [0.40, -0.06, 0.74];           // lead (front) arm reaching up, toward the nose = toward the lip
  delete p.fx;
  return p;
})();

// Drawings, keyed by column id, then side.
export const DRAWINGS = {
  trim:       { FS: POSES.trimFS,  BS: POSES.trimBS },
  C:          { FS: SNAP[5][1],    BS: C_BS },
  snap_whip:  { FS: SNAP[2][1],    BS: SNAP_WHIP_BS },
  snap_pause: { FS: SNAP[3][1],    BS: POSES.topBS },
};

export const SOURCES = {
  trim:       { FS: 'POSES.trimFS', BS: 'POSES.trimBS' },
  C:          { FS: 'SNAP[5] Recovery', BS: 'authored from POSES.trimBS' },
  snap_whip:  { FS: 'SNAP[2] Lip contact', BS: 'authored: mixPose(bottomBS, topBS, 0.5) + overrides' },
  snap_pause: { FS: 'SNAP[3] Extension + tail release', BS: 'POSES.topBS' },
};

export const SIDES = ['FS', 'BS'];
export const COLUMNS = ['trim', 'C', 'snap_whip', 'snap_pause'];
export const MOVES = {
  trim: { frames: ['trim'] },
  snap: { frames: ['snap_whip', 'snap_pause', 'C'], phases: ['swing', 'regather', 'boost'] },
};
export const PROVISIONAL = { BS: ['C', 'snap_whip'] };

// FS is the frontside pose ridden goofy on a left; BS is the backside pose ridden regular on a left.
export const renderOpts = (side) => ({ goofy: side === 'FS' ? 1 : 0, noFx: 1, noShadow: 1 });
