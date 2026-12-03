/* Surf Arcade water lab: deterministic arcade rules; all constants are provisional. */
const SurfEngine = (function(){
const clamp=(x,a,b)=>Math.max(a,Math.min(b,x)), mix=(a,b,t)=>a+(b-a)*t;
const spots={doho:{name:"Doho / mellow point",h:1.5,width:10,peel:3.2,power:2.1,risk:.28,length:105,window:2.6,dir:1},jetty:{name:"Jetties / beachbreak",h:2.7,width:8,peel:5.2,power:3.6,risk:.62,length:115,window:1.6,dir:1},chopes:{name:"Chopes / heavy reef",h:5,width:7,peel:7.2,power:5.5,risk:1,length:135,window:1,dir:-1}};
const boards={log:{name:"9'2 log",glide:1.24,turn:.65,hold:.72,volume:72,length:2.8,width:.57},fish:{name:"5'6 twin fish",glide:1.13,turn:1.12,hold:.74,volume:34,length:1.68,width:.53},short:{name:"6'0 thruster",glide:1,turn:1.18,hold:1,volume:30,length:1.83,width:.48},step:{name:"6'8 step-up",glide:.92,turn:.91,hold:1.3,volume:37,length:2.03,width:.49}};
function create(cfg={}){let w=spots[cfg.spot]||spots.doho,b=boards[cfg.board]||boards.log; b={...b,volume:b.volume*(cfg.volume||1),turn:b.turn*(cfg.turn||1),hold:b.hold*(cfg.hold||1),glide:b.glide*(cfg.volume||1)**.25};const practice=cfg.mode!=="classic";return {w,b,cfg,phase:practice?"ride":"out",t:0,rideTime:0,x:practice?3:0,z:practice?w.width*.42:18,v:practice?w.peel+1.5:0,heading:0,stamina:100,balance:100,score:0,peakSpeed:0,pocket:0,compression:0,lastPump:false,lastAction:false,lastTurn:false,lastDuck:false,lastPop:false,turnDelay:0,duck:0,barrel:0,bestBarrel:0,moves:0,pumps:0,pumpAttempts:0,reason:"",message:practice?"Find the pocket":"Paddle out past the whitewater",msgTime:2,stall:0,lastSteer:0,combo:0,paddleSpeed:0,passed:0,attempts:0,air:0,lipCooldown:0};}
function say(s,m){s.message=m;s.msgTime=1.8;}
function finish(s,reason,win=false){s.phase=win?"done":"wipeout";s.reason=reason;s.score=Math.round(s.score);}
function tick(s,i,dt){dt=clamp(dt,0,.05);if(["done","wipeout"].includes(s.phase))return;s.t+=dt;s.msgTime=Math.max(0,s.msgTime-dt);s.turnDelay=Math.max(0,s.turnDelay-dt);s.lipCooldown=Math.max(0,s.lipCooldown-dt);const w=s.w,b=s.b, sx=clamp(i.x||0,-1,1),sy=clamp(i.y||0,-1,1);
const turn=!!i.turn&&!s.lastTurn,duck=!!i.duck&&!s.lastDuck,pop=!!i.pop&&!s.lastPop,action=!!i.action&&!s.lastAction,pump=!!i.pump;
s.lastTurn=!!i.turn;s.lastDuck=!!i.duck;s.lastPop=!!i.pop;s.lastAction=!!i.action;
if(s.phase==="out"||s.phase==="ready"||s.phase==="catch"){
const phase=s.phase,swim=(i.paddle?2.5:0)*b.glide*(.65+s.stamina/280);
s.duck=Math.max(0,s.duck-dt);if(duck&&phase==="out"&&s.duck===0){s.duck=.9;s.stamina=Math.max(0,s.stamina-6-b.volume*.075);say(s,"Duck dive");}
if(phase==="out"){s.x=clamp(s.x+sx*dt*3,-12,12);s.z=Math.max(0,s.z-(swim+Math.max(0,-sy)*.7)*dt);s.stamina=clamp(s.stamina+(i.paddle?-2:3)*dt,0,100);const elapsed=s.t%5;if(elapsed<dt&&s.z>2){s.passed++;if(s.duck<=0){s.z+=2+w.risk*4;s.stamina=Math.max(0,s.stamina-10);say(s,"Whitewater pushed you back");}else say(s,"Through the set");}if(s.z<=1){s.phase="ready";s.z=0;say(s,"Lineup reached — TURN when ready");}}
else if(phase==="ready"){s.x=clamp(s.x+sx*dt*3,-12,12);s.stamina=Math.min(100,s.stamina+dt*5);if(turn){s.phase="catch";s.attempts++;s.catchTime=0;s.paddleSpeed=0;say(s,"Paddle into the wave");}}
else {s.catchTime+=dt;s.x=clamp(s.x+sx*dt*2,-12,12);s.paddleSpeed=clamp(s.paddleSpeed+(i.paddle?3*b.glide:-2)*dt,0,6);s.stamina=clamp(s.stamina+(i.paddle?-4:1)*dt,0,100);const window=w.window*(.8+b.volume/150),timing=Math.abs(s.catchTime-3.2);if(pop){if(timing<window*.5&&Math.abs(s.x)<(3.8-w.risk*1.8)&&s.paddleSpeed>2.4+w.risk*.6){s.phase="ride";s.rideTime=0;s.x=3;s.z=w.width*.36;s.v=w.peel+1.5;s.balance=100;say(s,"Clean takeoff");}else if(timing>window*.5&&s.catchTime<3.2){say(s,"Too early — keep paddling");}else finish(s,"Missed takeoff");}else if(s.catchTime>3.2+window*.5)finish(s,"Wave passed you");}
return;}
s.rideTime+=dt;s.pocket=w.peel*s.rideTime;const rel=s.x-s.pocket, face=s.z/w.width;
const steerMode=s.cfg.controls||"analog";let target=sy*1.05; if(steerMode==="direct")target=sy*1.35;if(steerMode==="assist")target=sy*.92+(Math.abs(sy)<.08?(.43-face)*1.4:0);
s.heading=mix(s.heading,target,1-Math.exp(-dt*5*b.turn*(1+s.compression*.2)));
const speedBefore=s.v, vertical=Math.sin(s.heading)*s.v*.55;
const pocketPower=Math.exp(-Math.pow((rel-5)/(9-w.risk*3),2)),facePower=clamp(1-Math.abs(face-.43)*1.45,0,1);
s.compression=clamp(s.compression+(pump?1.8:-3)*dt,0,1);
if(s.lastPump&&!pump){s.pumpAttempts++;const quality=clamp(s.releaseLoad||0,0,1)*clamp(.6+Math.abs(s.heading),0,1)*pocketPower*facePower;if(quality>.20){s.v+=quality*2.6*b.glide;s.pumps++;say(s,"Good pump");}s.releaseLoad=0;}
if(pump)s.releaseLoad=s.compression;s.lastPump=pump;
const carve=Math.abs(s.heading)>.32;
s.v=clamp(s.v+dt*(w.power*pocketPower*facePower*b.glide+vertical*.19-.15*s.v-Math.max(0,rel-8)*.38-(carve?.6:0)+sx*.65-(i.rail?.8:0)),0,17);
const along=s.v*Math.cos(s.heading)*(.94+sx*.06);
s.x+=along*dt;s.z+=vertical*dt;
const risk= Math.max(0,Math.abs(s.heading)*s.v/(8*b.hold)-.85)*w.risk;
const high=face<.12, low=face>.91, barrel=w.risk>.8&&rel>0&&rel<6&&face>.17&&face<.58;
if(barrel){s.barrel+=dt;s.bestBarrel=Math.max(s.bestBarrel,s.barrel);s.score+=dt*18;if(!i.rail)s.balance-=dt*18*w.risk/b.hold;else s.balance=Math.min(100,s.balance+dt*3);}else{s.barrel=0;}
if(high)s.balance-=dt*(15+w.risk*28)/(b.hold*(i.rail?1.35:1));if(low)s.v=Math.max(0,s.v-dt*3.2);
s.balance=clamp(s.balance+dt*(5-risk*30-(rel<1?20*w.risk:0)),0,100);
const flick=Math.abs(sy-s.lastSteer)>1.25; s.lastSteer=sy;
if((action||flick)&&s.lipCooldown<=0){if(face<.37&&s.v> w.peel+1.1&&rel>0&&s.balance>30){s.moves++;s.score+=55+Math.round(s.v*4);s.v*=.90;s.balance-=w.risk*8;s.lipCooldown=1.25;s.z=Math.max(s.z,w.width*.15);s.heading=.65;say(s,flick?"Power snap":"Top turn");}else if(face>.32&&face<.85&&s.v>w.peel&&s.balance>35){s.moves++;s.score+=28;s.v*=.93;s.lipCooldown=1.25;say(s,"Rail carve");}else {s.balance-=7;say(s,"Not enough speed / poor position");}}
s.peakSpeed=Math.max(s.peakSpeed,s.v);s.score+=dt*(1+4*pocketPower+(carve?1.5:0));
s.stall=(s.v<w.peel*.55||rel>19)?s.stall+dt:Math.max(0,s.stall-dt*2);
if(rel< -2.5-w.width*.1)finish(s,"Caught by whitewater");else if(s.z<-.45||s.balance<=0)finish(s,"Caught rail / lip");else if(s.z>w.width*1.35||s.stall>3)finish(s,"Lost wave energy");else if(s.pocket>w.length)finish(s,"Wave completed",true);
}
function snapshot(s){return {spot:s.w.name,board:s.b.name,mode:s.cfg.mode||"practice",controls:s.cfg.controls||"analog",duration:+s.rideTime.toFixed(2),score:Math.round(s.score),peakSpeed:+s.peakSpeed.toFixed(2),barrel:+s.bestBarrel.toFixed(2),moves:s.moves,pumps:s.pumps,pumpAttempts:s.pumpAttempts,outcome:s.reason||s.phase};}
return {spots,boards,create,tick,snapshot,clamp};
})();
if(typeof module!=='undefined')module.exports=SurfEngine;
