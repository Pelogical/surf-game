const E=require("./engine.js");
const assert=require("node:assert/strict");
function run(cfg,control,seconds){const s=E.create(cfg);let reverse=0,peakAngle=0;for(let j=0;j<seconds*120&&!["done","wipeout"].includes(s.phase);j++){const x=s.x;E.tick(s,control(s,j/120),1/120);if(s.x<x&&s.phase==="ride")reverse+=x-s.x;peakAngle=Math.max(peakAngle,Math.abs(s.heading));assert.ok(Number.isFinite(s.v));}return {s,reverse,peakAngle};}
const cut=(s,t)=>t<.8?{x:-1,y:1}:t<1.4?{y:-1}:t<2.15?{x:1,y:1}:{};
const mellow=run({spot:"doho",board:"log"},()=>({}),30);
assert.equal(mellow.s.phase,"ride");assert.ok(mellow.s.rideTime>=29.9);assert.ok(mellow.s.shoreDistance>2*mellow.s.lineDistance);
const cb=run({spot:"doho",board:"short",drill:"cutback"},cut,4);
assert.equal(cb.s.phase,"ride");assert.ok(cb.peakAngle>3);assert.ok(cb.reverse>5);assert.equal(cb.s.cutbacks,1);assert.ok(cb.s.pumpEnergy>0);assert.ok(Math.cos(cb.s.heading)>.25);
const spam=run({spot:"doho",board:"short"},(s,t)=>({y:Math.sin(t*16*Math.PI)>0?1:-1}),10);
assert.equal(spam.s.pumpEnergy,0);assert.equal(spam.s.moves,0);
const up=run({spot:"doho",board:"log"},()=>({y:-1}),.5),down=run({spot:"doho",board:"log"},()=>({y:1}),.5);assert.ok(up.s.pitch<-.1);assert.ok(down.s.pitch>.1);
const boost=run({spot:"doho",board:"log"},(s,t)=>({y:t%.9<.25?1:t%.9<.5?-1:0}),3);assert.ok(boost.s.pumps>=3);assert.ok(boost.s.peakSpeed>6);assert.ok(boost.s.pumpEnergy>0);
for(const stance of ["regular","goofy"]){for(const dir of [1,-1]){const a=E.stanceInfo(stance,dir);assert.equal(a.frontFoot,stance==="regular"?"left":"right");assert.equal(a.backFoot,stance==="regular"?"right":"left");assert.equal(a.frontside,(stance==="regular")===(dir===1));assert.equal(a.joystick,stance==="regular"?"right":"left");}}
const mirror=E.create({spot:"doho",board:"short",drill:"cutback"});mirror.w={...mirror.w,dir:-1};for(let j=0;j<480;j++){let input=cut(mirror,j/120);if(input.x)input.x*=-1;E.tick(mirror,input,1/120);}assert.ok(Math.abs(mirror.x-cb.s.x)<.001);assert.ok(Math.abs(mirror.z-cb.s.z)<.001);
const classic=run({spot:"doho",board:"log",mode:"classic"},(s,t)=>s.phase==="out"?{paddle:true,duck:s.t%5>4.2&&s.t%5<4.5}:s.phase==="ready"?{turn:true}:s.phase==="catch"?{paddle:true,pop:s.catchTime>3.05}:{},18);assert.equal(classic.s.phase,"ride");
const gradual=E.create({spot:"doho",board:"short"});let rates=[];for(let j=0;j<72;j++){E.tick(gradual,{x:.8},1/120);if(j===12||j===36||j===71)rates.push(Math.abs(gradual.omega));}assert.ok(rates[0]<rates[1]&&rates[1]<rates[2]);
const turn=E.create({spot:"doho",board:"short"});let chargeBefore=0,chargeAfter=0;for(let j=0;j<252;j++){let t=j/120;if(j===120)chargeBefore=turn.flow;E.tick(turn,t<1?{y:t%.9<.25?1:t%.9<.5?-1:0}:t<1.12?{x:-1,action:true}:{},1/120);if(j===120)chargeAfter=turn.flow;}assert.ok(chargeBefore>=44);assert.ok(chargeAfter<chargeBefore-30);assert.equal(turn.powerTurns,1);assert.ok(turn.turnEnergy>0);assert.ok(turn.peakSpeed>7);assert.equal(turn.phase,"ride");
const early=run({spot:"doho",board:"short"},()=>({action:true}),.3);assert.equal(early.s.powerTurns,0);assert.equal(early.s.turnEnergy,0);
console.log(JSON.stringify({mellow:E.snapshot(mellow.s),cutback:{...E.snapshot(cb.s),reverseMeters:cb.reverse,maxHeadingDegrees:cb.peakAngle*180/Math.PI},spam:E.snapshot(spam.s),boost:E.snapshot(boost.s),powerTurn:{...E.snapshot(turn),chargeBefore,chargeAfter,rates},mirrored:"PASS",classic:E.snapshot(classic.s)},null,2));
