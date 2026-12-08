// ================= RIDING STYLES =================
// A style is one small set of numbers that the physics-driven pose builder and the controller's body timing read.
// Every move is built once; a style changes how the body expresses it, never the board's physics: speed, turn
// rate, grip, pump gain, air height and barrel fit are identical for every style. Body proportions are the same too,
// so a style never lets you fit a tighter tube. (Decision: styles are personality, not power.)
//
// Fields (all dimensionless, 1 = the neutral baseline):
//   width      stance width (foot spacing)            comp     resting compression added to every move (0..)
//   turnComp   extra compression the body takes in turns (g-load and rail)
//   tuck       rear-knee tuck strength in turns and compressions (rear knee drives in toward the front foot)
//   hipFore    weight bias toward the front foot while trimming (+ front, - back)
//   torso      forward bend at the waist (good surfers bend at the knees; low = upright chest)
//   armLow     how low the hands are carried (+ lower), armWide: how far out, armAct: how much the arms drive turns
//   lead       how far ahead the head and shoulders lead a rotation (seconds of anticipation)
//   flow       how smoothly the body moves between targets (low = snappy, high = drawn out)
//   pumpT      pumping rhythm (period multiplier) and pumpBody: how much the body rises and sinks in a pump
//   extend     how hard the body extends out of a compression (explosive vs gradual)
//   tube       barrel posture: 'tall' (stand where it fits), 'compact', 'drag' (trailing hand on the face)
//   air        air posture: tuck (knees up), arms (arms up/out)
const STYLES = {
  fundamentals: { name: 'Fundamentals', arch: 'Balanced baseline', width: 1, comp: 0.0, turnComp: 1, tuck: 0.8, hipFore: 0.1, torso: 0.15, armLow: 0, armWide: 1, armAct: 1, lead: 0.32, flow: 1, pumpT: 1, pumpBody: 1, extend: 1, tube: 'compact', air: { tuck: 0.5, arms: 0.5 } },
  groundswell: { name: 'Groundswell', arch: 'Classic and effortless', width: 0.92, comp: -0.06, turnComp: 0.85, tuck: 0.9, hipFore: 0.12, torso: 0.05, armLow: 0.08, armWide: 0.8, armAct: 0.55, lead: 0.42, flow: 1.6, pumpT: 1.25, pumpBody: 0.6, extend: 0.7, tube: 'tall', air: { tuck: 0.3, arms: 0.3 } },
  low_pro: { name: 'Low Pro', arch: 'Low and compressed', width: 1.12, comp: 0.18, turnComp: 1.25, tuck: 1.1, hipFore: 0.05, torso: 0.22, armLow: 0.06, armWide: 1.1, armAct: 0.9, lead: 0.3, flow: 0.9, pumpT: 0.9, pumpBody: 1.2, extend: 0.9, tube: 'compact', air: { tuck: 0.8, arms: 0.4 } },
  heavy_rail: { name: 'Heavy Rail', arch: 'Aggressive power surfing', width: 1.08, comp: 0.08, turnComp: 1.5, tuck: 1.35, hipFore: 0.0, torso: 0.18, armLow: -0.04, armWide: 1.25, armAct: 1.5, lead: 0.28, flow: 0.7, pumpT: 1.05, pumpBody: 1.3, extend: 1.5, tube: 'drag', air: { tuck: 0.6, arms: 0.7 } },
  long_line: { name: 'Long Line', arch: 'Smooth rail surfing', width: 1.0, comp: 0.05, turnComp: 1.15, tuck: 1.0, hipFore: 0.08, torso: 0.1, armLow: 0.1, armWide: 0.75, armAct: 0.6, lead: 0.45, flow: 1.9, pumpT: 1.3, pumpBody: 0.7, extend: 0.8, tube: 'tall', air: { tuck: 0.4, arms: 0.3 } },
  fly_line: { name: 'Fly Line', arch: 'Explosive progressive surfing', width: 0.88, comp: 0.02, turnComp: 1.1, tuck: 1.0, hipFore: 0.0, torso: 0.12, armLow: -0.1, armWide: 1.35, armAct: 1.35, lead: 0.24, flow: 0.55, pumpT: 0.8, pumpBody: 1.15, extend: 1.6, tube: 'compact', air: { tuck: 1.0, arms: 1.0 } },
  drift: { name: 'Drift', arch: 'Relaxed free surfing', width: 0.95, comp: -0.02, turnComp: 0.9, tuck: 0.7, hipFore: -0.05, torso: 0.28, armLow: 0.12, armWide: 1.5, armAct: 0.7, lead: 0.5, flow: 1.4, pumpT: 1.35, pumpBody: 0.5, extend: 0.6, tube: 'drag', air: { tuck: 0.4, arms: 0.9 } },
  heat_mode: { name: 'Heat Mode', arch: 'Technical competitive surfing', width: 1.02, comp: 0.06, turnComp: 1.1, tuck: 1.05, hipFore: 0.1, torso: 0.14, armLow: 0.0, armWide: 0.9, armAct: 0.85, lead: 0.3, flow: 0.8, pumpT: 0.85, pumpBody: 1.0, extend: 1.1, tube: 'compact', air: { tuck: 0.7, arms: 0.5 } },
  pit_rat: { name: 'Pit Rat', arch: 'Compact barrel specialist', width: 1.05, comp: 0.12, turnComp: 1.2, tuck: 1.25, hipFore: -0.02, torso: 0.2, armLow: 0.05, armWide: 0.85, armAct: 0.8, lead: 0.36, flow: 1.1, pumpT: 1.0, pumpBody: 0.9, extend: 0.9, tube: 'drag', air: { tuck: 0.6, arms: 0.4 } },
};
let styleId = 'fundamentals';
const ST = () => STYLES[styleId] || STYLES.fundamentals;
