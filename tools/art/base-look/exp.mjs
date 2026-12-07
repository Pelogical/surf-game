import { MOVES, poseFor, renderOpts } from '/home/user/surf-game/tools/art/sprites/poses.mjs';
import fs from 'node:fs';
const pick=['trim','takeoff','pump','bottom_turn','snap','cutback','held_wrap','carve','floater','air','air_spin','tube','hand_drag','wipeout_over_top','wipeout_whitewater','lineup_paddle'];
const out={};
for(const id of pick){const mv=MOVES[id];out[id]={};for(const side of ['FS','BS']){out[id][side]=mv.frames.map((c,i)=>({p:poseFor(c,side),o:renderOpts(c,side),ph:mv.phases[i],c}))}}
fs.writeFileSync('moves.json',JSON.stringify(out));console.log(fs.statSync('moves.json').size);
