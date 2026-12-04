import { hashInit, hashStr, hex8, canonical } from './hash.js';

// Files that affect simulation results, in hashing order.
export const SIM_FILES = ['sim.json', 'section_types.json', 'moves.json', 'move_modifiers.json', 'combos.json', 'breaks.json'];

// files: { 'sim.json': object, ... }
export function buildContent(files) {
  const content = {
    sim: files['sim.json'],
    sectionTypes: files['section_types.json'].sectionTypes,
    moves: files['moves.json'].moves,
    modifiers: files['move_modifiers.json'].modifiers,
    combos: files['combos.json'].combos,
    breaks: files['breaks.json'].breaks,
  };
  let h = hashInit();
  for (const f of SIM_FILES) h = hashStr(h, f + ':' + canonical(files[f]) + ';');
  content.dataHash = hex8(h);
  // Experiment files: not part of dataHash, so timed-release fixtures are unaffected.
  if (files['free.json']) { content.free = files['free.json']; content.trig = files['trig_q10.json'].sin; }
  return content;
}

// Browser loader. baseUrl ends with '/'.
export async function fetchContent(baseUrl) {
  const files = {};
  await Promise.all([...SIM_FILES, 'free.json', 'trig_q10.json'].map(async f => { files[f] = await (await fetch(baseUrl + f)).json(); }));
  return buildContent(files);
}
