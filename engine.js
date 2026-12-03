/* Surf Arcade water lab: deterministic arcade rules; all constants are provisional. */
const SurfEngine = (function(){
const clamp=(x,a,b)=>Math.max(a,Math.min(b,x)), mix=(a,b,t)=>a+(b-a)*t;
const spots={doho:{name:"Doho / mellow point",h:1.05,width:11,peel:1.4,shoreSpeed:3.7,power:2.1,risk:.28,length:105,window:2.6,dir:1},jetty:{name:"Jetties / beachbreak",h:2.7,width:8,peel:5.2,shoreSpeed:3.2,power:3.6,risk:.62,length:115,window:1.6,dir:1},chopes:{name:"Chopes / heavy reef",h:5,width:7,peel:7.2,shoreSpeed:3.6,power:5.5,risk:1,length:135,window:1,dir:-1}};
const boards={log:{name:"9'2 log",glide:1.24,turn:.65,hold:.72,volume:72,length:2.8,width:.57},fish:{name:"5'6 twin fish",glide:1.13,turn:1.12,hold:.74,volume:34,length:1.68,width:.53},short:{name:"6'0 thruster",glide:1,turn:1.18,hold:1,volume:30,length:1.83,width:.48},step:{name:"6'8 step-up",glide:.92,turn:.91,hold:1.3,volume:37,length:2.03,width:.49}};
function profile(s,x,z){const w=s.w,d=x-s.pocket,face=Math.max(0,z)/w.width;const t=Math.max(0,Math.min(1,face));const arc=1-t*t*(3-2*t);const back=z<0?Math.exp(-Math.pow(z/(w.width*.55),2)):1;const shoulder=.55+.45*Math.exp(-Math.pow(Math.max(0,d-7)/(w.risk<.4?24:16),2));const broken=.64+.36/(1+Math.exp(-d*1.3));return w.h*arc*back*shoulder*broken;}
function stanceInfo(stance,dir,heading=0){const goofy=stance==='goofy',chest=goofy?-1:1,frontFoot=goofy?'right':'left';return {frontFoot,backFoot:goofy?'left':'right',chest,frontside:chest*dir*Math.cos(heading)>0,joystick:goofy?'left':'right'};}
function trimHeading(w){return Math.atan2(w.shoreSpeed,w.peel+.25);}
function entrySpeed(w){return Math.hypot(w.peel+.25,w.shoreSpeed);}
function create(cfg={}){let w=spots[cfg.spot]||spots.doho,b=boards[cfg.board]||boards.log; b={...b,volume:b.volume*(cfg.volume||1),turn:b.turn*(cfg.turn||1),hold:b.hold*(cfg.hold||1),glide:b.glide*(cfg.volume||1)**.25};const practice=cfg.mode!=="classic";return {w,b,cfg,phase:practice?"ride":"out",t:0,rideTime:0,x:practice?(cfg.drill==="cutback"?14:3):0,z:practice?w.width*(cfg.drill==="cutback"?.76:cfg.drill==="drop"?.15:.42):18,v:practice?(cfg.drill==="cutback"?Math.max(5,entrySpeed(w)):entrySpeed(w)):0,heading:practice?(cfg.drill==="cutback"?trimHeading(w)*.85:trimHeading(w)):0,shore:0,shoreDistance:0,lineDistance:0,stamina:100,balance:100,score:0,peakSpeed:0,pocket:0,compression:0,lastPump:false,lastAction:false,lastTurn:false,lastDuck:false,lastPop:false,turnDelay:0,duck:0,barrel:0,bestBarrel:0,moves:0,pumps:0,pumpAttempts:0,reason:"",message:practice?"Find the pocket":"Paddle out past the whitewater",msgTime:2,stall:0,lastSteer:0,combo:0,paddleSpeed:0,passed:0,attempts:0,air:0,lipCooldown:0};}
function say(s,m){s.message=m;s.msgTime=1.8;}
function finish(s,reason,win=false){s.phase=win?"done":"wipeout";s.reason=reason;s.score=Math.round(s.score);}
function tick(s,i,dt){dt=clamp(dt,0,.05);if(["done","wipeout"].includes(s.phase))return;s.t+=dt;s.msgTime=Math.max(0,s.msgTime-dt);s.turnDelay=Math.max(0,s.turnDelay-dt);s.lipCooldown=Math.max(0,s.lipCooldown-dt);const w=s.w,b=s.b, sx=clamp(i.x||0,-1,1),sy=clamp(i.y||0,-1,1);
const turn=!!i.turn&&!s.lastTurn,duck=!!i.duck&&!s.lastDuck,pop=!!i.pop&&!s.lastPop,action=!!i.action&&!s.lastAction,pump=!!i.pump;
s.lastTurn=!!i.turn;s.lastDuck=!!i.duck;s.lastPop=!!i.pop;s.lastAction=!!i.action;
if(s.phase==="out"||s.phase==="ready"||s.phase==="catch"){
const phase=s.phase,swim=(i.paddle?2.5:0)*b.glide*(.65+s.stamina/280);
s.duck=Math.max(0,s.duck-dt);if(duck&&phase==="out"&&s.duck===0){s.duck=.9;s.stamina=Math.max(0,s.stamina-6-b.volume*.075);say(s,"Duck dive");}
if(phase==="out"){s.x=clamp(s.x+sx*w.dir*dt*3,-12,12);s.z=Math.max(0,s.z-(swim+Math.max(0,-sy)*.7)*dt);s.stamina=clamp(s.stamina+(i.paddle?-2:3)*dt,0,100);const elapsed=s.t%5;if(elapsed<dt&&s.z>2){s.passed++;if(s.duck<=0){s.z+=2+w.risk*4;s.stamina=Math.max(0,s.stamina-10);say(s,"Whitewater pushed you back");}else say(s,"Through the set");}if(s.z<=1){s.phase="ready";s.z=0;say(s,"Lineup reached — TURN when ready");}}
else if(phase==="ready"){s.x=clamp(s.x+sx*dt*3,-12,12);s.stamina=Math.min(100,s.stamina+dt*5);if(turn){s.phase="catch";s.attempts++;s.catchTime=0;s.paddleSpeed=0;say(s,"Paddle into the wave");}}
else {s.catchTime+=dt;s.x=clamp(s.x+sx*w.dir*dt*2,-12,12);s.paddleSpeed=clamp(s.paddleSpeed+(i.paddle?3*b.glide:-2)*dt,0,6);s.stamina=clamp(s.stamina+(i.paddle?-4:1)*dt,0,100);const window=w.window*(.8+b.volume/150),timing=Math.abs(s.catchTime-3.2);if(pop){if(timing<window*.5&&Math.abs(s.x)<(3.8-w.risk*1.8)&&s.paddleSpeed>2.4+w.risk*.6){s.phase="ride";s.rideTime=0;s.x=3;s.z=w.width*.36;s.v=entrySpeed(w);s.heading=trimHeading(w);s.balance=100;say(s,"Clean takeoff");}else if(timing>window*.5&&s.catchTime<3.2){say(s,"Too early — keep paddling");}else finish(s,"Missed takeoff");}else if(s.catchTime>3.2+window*.5)finish(s,"Wave passed you");}
return;}
return ride(s,i,dt,w,b,sx,sy,action,say,finish);
}
const ride = function(s,i,dt,w,b,sx,sy,action,say,finish){
 const clamp=(v,a,b)=>Math.max(a,Math.min(b,v)), blend=(a,b,t)=>a+(b-a)*t, smooth=(a,b,v)=>{let t=clamp((v-a)/(b-a),0,1);return t*t*(3-2*t);}, wrap=a=>Math.atan2(Math.sin(a),Math.cos(a));
 if(s.energy==null){s.energy=.5*s.v*s.v+9.8*profile(s,s.x,s.z);s.omega=0;s.pitch=0;s.roll=0;s.steer=0;s.weight=0;s.pumpState=null;s.pumpCooldown=0;s.cutbacks=0;s.arc=0;s.backTime=0;s.returning=false;s.riskTime=0;s.slip=0;s.pumpEnergy=0;s.boost=0;s.boostWork=0;s.boostLeft=0;s.pumpHeld=0;s.trace=[];s.traceClock=0;s.lastTravel=s.x;s.compression=.35;s.flow=0;s.lean=0;s.powerTurn=null;s.turnBoostLeft=0;s.turnBoostWork=0;s.powerTurns=0;s.turnEnergy=0;s.flowPeak=0;s.flowDebt=0;s.turnVisual=0;s.turnSide=0;}
 const oldH=profile(s,s.x,s.z),oldX=s.x,oldZ=s.z,oldHeading=s.heading,oldRel=s.x-s.pocket;
 s.rideTime+=dt;s.pocket=w.peel*s.rideTime;s.shore=w.shoreSpeed*s.rideTime;
 const rel=s.x-s.pocket, face=s.z/w.width,mode=s.cfg.controls||"analog", assisted=mode==="assist",responsive=mode==="direct",baseline=mode==="wave";
 const targetSteer=baseline?clamp(wrap(trimHeading(w)+sy*1.05-s.heading)*1.7,-1,1):-sx*w.dir;
 const targetWeight=baseline?clamp(Math.sin(s.heading)*.8,-1,1):sy;
 s.steer=blend(s.steer,targetSteer,1-Math.exp(-dt*(responsive?20:13)));
 s.weight=blend(s.weight,targetWeight,1-Math.exp(-dt*12));
 const rear=Math.max(0,s.weight),front=Math.max(0,-s.weight);
 const leanTarget=s.steer; const opposing=s.lean*leanTarget<0; s.lean=blend(s.lean,leanTarget,1-Math.exp(-dt*(opposing?13:Math.abs(leanTarget)<.05?13:8)));
 s.compression=blend(s.compression,clamp(.30+rear*.48+Math.abs(s.lean)*.22-front*.18,0,1),1-Math.exp(-dt*9));
 const grip=(7+8*b.hold)*(1+.45*rear)*(i.rail?1.18:1);
 const maxOmega=Math.min((responsive?2.9:2.25)*b.turn*(1+.28*rear),grip/Math.max(s.v,2.8));
 let omegaTarget=Math.sign(s.lean)*Math.pow(Math.abs(s.lean),1.45)*maxOmega;
 if((assisted||baseline||(w.risk<.4&&b.length>2.4))&&Math.abs(s.steer)<.08&&Math.abs(s.weight)<.12&&Math.abs(wrap(s.heading-trimHeading(w)))<.85){const desired=Math.asin(clamp((w.shoreSpeed+(.45-face)*2.4)/Math.max(s.v,w.shoreSpeed+.02),.15,.999));omegaTarget=clamp(wrap(desired-s.heading)*2.8,-.9,.9);}
 if(s.powerTurn){const p=s.powerTurn;const elapsed=s.rideTime-p.start;const remaining=wrap(p.target-s.heading);const shape=Math.sin(Math.PI*clamp(elapsed/p.duration,0,1));omegaTarget=clamp(remaining*5,-maxOmega*(1+.55*shape),maxOmega*(1+.55*shape));s.turnVisual=shape;s.turnSide=p.side;}
 s.omega=blend(s.omega,omegaTarget,1-Math.exp(-dt/(responsive?.075:assisted?.105:.15/b.turn)));
 s.heading=wrap(s.heading+s.omega*dt);
 const load=Math.abs(s.v*s.omega),rail=clamp(load/Math.max(grip,1),0,1);
 s.roll=blend(s.roll,(-s.lean*.40+s.omega*w.dir*.12),1-Math.exp(-dt*10));s.pitch=blend(s.pitch,s.weight*.21,1-Math.exp(-dt*10));
 const pocketWidth=w.risk<.4?13:w.risk<.8?9:6;
 const pocketPower=Math.exp(-Math.pow((rel-4)/pocketWidth,2)),facePower=clamp(1-Math.abs(face-.42)*.9,.15,1);
 const wavePower=(w.risk<.4?(b.length>2.4?1.05:1.35):w.risk<.8?8.5:15.5)*pocketPower*facePower*b.glide+.32;
 const drag=(.021/b.glide+.005*rail/b.hold)*s.v**3;
 const reference=w.risk<.4?7:w.risk<.8?10:12;
 const speedFlow=clamp(s.v/reference,0,1); const flowTarget=clamp(speedFlow*76+Math.abs(s.lean)*speedFlow*24,0,100)*clamp(pocketPower*1.6,.20,1)*clamp(s.balance/65,0,1);
 s.flowDebt=Math.max(0,s.flowDebt-dt*13);s.flow=blend(s.flow,Math.max(0,flowTarget-s.flowDebt),1-Math.exp(-dt*(flowTarget>s.flow?2.6:4.0)));s.flowPeak=Math.max(s.flowPeak,s.flow);
 if(action&&!s.powerTurn&&s.lipCooldown<=0){if(s.flow>=44&&s.v>2.8&&face>.10&&face<.95&&pocketPower>.12&&s.balance>30){const sign=Math.abs(targetSteer)>.18?Math.sign(targetSteer):Math.sign(wrap(trimHeading(w)-s.heading))||1;const charge=s.flow;const angle=(.72+charge*.012)*(b.length>2.4?.8:1);s.powerTurn={start:s.rideTime,duration:.78,side:sign,target:wrap(s.heading+sign*angle),charge,initial:s.heading};s.flowDebt=Math.min(95,s.flowDebt+42);s.flow=Math.max(0,s.flow-42);s.lipCooldown=1.5;say(s,face<.36?'POWER SNAP':'POWER CARVE');}else say(s,'BUILD FLOW — pump or load a rail');}
 if(s.powerTurn&&s.rideTime-s.powerTurn.start>=s.powerTurn.duration){const p=s.powerTurn;s.powerTurn=null;s.turnVisual=0;const arc=Math.abs(wrap(s.heading-p.initial));if(arc>.5&&s.balance>25&&face>.04&&face<1.05&&rel>-1.5){const delta=Math.min(Math.max(0,reference+.8-s.v),1.0+p.charge*.023);s.turnBoostWork=.5*((s.v+delta)**2-s.v**2);s.turnBoostLeft=.30;s.boost=1;s.powerTurns++;s.moves++;s.score+=Math.round(35+p.charge);say(s,'TURN RELEASE — BOOST');}else say(s,'TURN LOST — recover');}
 if(s.turnBoostLeft>0){const slice=Math.min(dt,s.turnBoostLeft),work=s.turnBoostWork*slice/Math.max(s.turnBoostLeft,.0001);s.energy+=work;s.turnEnergy+=work;s.turnBoostWork-=work;s.turnBoostLeft-=slice;}
 s.energy+=(wavePower-drag-(i.rail?1.3:0)-rear*.65-front*Math.max(0,-face)*2)*dt;
 // Arcade pump: intentional nose-up load followed by a forward press. No turn required.
 s.pumpCooldown=Math.max(0,s.pumpCooldown-dt);
 s.boost=Math.max(0,s.boost-dt*1.6);
 const pumpInput=baseline?-targetWeight:-sy;
 if(pumpInput<-.55&&s.pumpCooldown<=0){if(!s.pumpState)s.pumpState={t:s.rideTime,held:0};s.pumpState.held+=dt;}
 if(s.pumpState){const p=s.pumpState,age=s.rideTime-p.t;
 if(pumpInput>.55||age>1.65){s.pumpAttempts++;
 if(pumpInput>.55&&p.held>=.14&&age<=1.65&&s.v>1.4&&face>-.03&&face<1.08&&pocketPower>.10&&s.balance>15){
 const factor=b.length>2.4?.70:b.turn>1.05?1.12:1;
 const cap=w.risk<.4?7.0:w.risk<.8?10:12;
 const delta=Math.min(Math.max(0,cap-s.v),1.55*factor*(.65+.35*pocketPower));
 const work=.5*((s.v+delta)**2-s.v**2);
 if(work>.05){s.boostWork=work;s.boostLeft=.22;s.boost=1;s.pumps++;say(s,"PUMP BOOST");}
 s.pumpCooldown=.46;
 }s.pumpState=null;}}
 if(s.boostLeft>0){const slice=Math.min(dt,s.boostLeft),work=s.boostWork*slice/Math.max(s.boostLeft,.0001);s.energy+=work;s.pumpEnergy+=work;s.boostWork-=work;s.boostLeft-=slice;}
 // Resolve height and energy together. Position can travel in either down-line direction.
 let v0=Math.sqrt(Math.max(0,2*(s.energy-9.8*oldH)));v0=Math.min(v0,13);
 let nx=s.x+v0*Math.cos(s.heading)*dt,nz=s.z+(v0*Math.sin(s.heading)-w.shoreSpeed)*dt;
 let nh=profile(s,nx,nz),available=s.energy-9.8*nh;
 if(available<.12&&nh>oldH){let frac=clamp((s.energy-9.8*oldH-.12)/(9.8*(nh-oldH)),0,1);nx=blend(s.x,nx,frac);nz=blend(s.z,nz,frac);nh=profile(s,nx,nz);}
 s.lineDistance+=Math.abs(nx-s.x);s.shoreDistance+=nz-s.z+w.shoreSpeed*dt;s.x=nx;s.z=nz;s.v=Math.sqrt(Math.max(0,2*(s.energy-9.8*nh)));if(s.v>13){s.v=13;s.energy=9.8*nh+.5*169;}
 s.slip=clamp((load-grip*.86)/Math.max(1,grip),0,1);
 if(Math.cos(s.heading)<-.1){s.backTime+=dt;if(!s.returning){s.returning=true;s.returnStart=oldRel;s.returnX=oldX;s.returnMinX=s.x;s.returnMinRel=s.x-s.pocket;s.returnTime=0;}s.returnTime+=dt;}
 if(s.returning){s.returnMinX=Math.min(s.returnMinX,s.x);s.returnMinRel=Math.min(s.returnMinRel,s.x-s.pocket);if(Math.cos(s.heading)>.35){if(s.returnX-s.returnMinX>1.0&&s.returnStart-s.returnMinRel>2.5&&s.returnTime>.25&&s.rideTime-(s.lastCutback||-10)>2){s.cutbacks++;s.moves++;s.score+=65;s.lastCutback=s.rideTime;say(s,"Cutback — back to the pocket");}s.returning=false;}}
 s.arc+=Math.abs(wrap(s.heading-oldHeading));
 const high=s.z<.06*w.width,low=s.z>1.0*w.width,barrel=w.risk>.8&&rel>-.5&&rel<5.5&&face>.14&&face<.62;
 let risk=s.slip*35*w.risk+(high?18+26*w.risk:0)+(low?8+7*w.risk:0)+(barrel&&!i.rail?12/b.hold:0);
 if(s.x-s.pocket<-1.5)risk+=20*w.risk;
 if(barrel){s.barrel+=dt;s.bestBarrel=Math.max(s.bestBarrel,s.barrel);s.score+=dt*14;}else s.barrel=0;
 s.balance=clamp(s.balance+(7-risk)*dt,0,100);
 const fail=s.z<-.45?"Over the lip":s.z>w.width*1.28?"Lost the wave":s.x-s.pocket<-3-w.width*.12?"Caught by whitewater":s.balance<5?"Caught rail":null;
 s.riskTime=fail?s.riskTime+dt:Math.max(0,s.riskTime-dt*3);
 if(fail&&s.riskTime>.14&&s.msgTime<.2)say(s,fail+" — recover!");
 if(fail&&s.riskTime>(w.risk<.4?.75:.4)){finish(s,fail);return;}
 s.stall=s.v<1.3?s.stall+dt:Math.max(0,s.stall-dt*2);
 if(s.stall>2.6){finish(s,"Stalled on the face");return;}

 s.peakSpeed=Math.max(s.peakSpeed,s.v);s.score+=dt*(1+4*pocketPower+rail*1.8);
 s.traceClock+=dt;if(s.traceClock>=.099){s.traceClock=0;s.trace.push({t:+s.rideTime.toFixed(2),x:+s.x.toFixed(3),z:+s.z.toFixed(3),heading:+s.heading.toFixed(3),omega:+s.omega.toFixed(3),speed:+s.v.toFixed(3),energy:+s.energy.toFixed(3),pitch:+s.pitch.toFixed(3),roll:+s.roll.toFixed(3),weight:+s.weight.toFixed(3),steer:+s.steer.toFixed(3),pumpEnergy:+s.pumpEnergy.toFixed(3),boost:+s.boost.toFixed(3),flow:+s.flow.toFixed(2),lean:+s.lean.toFixed(3),turnVisual:+s.turnVisual.toFixed(3),turnEnergy:+s.turnEnergy.toFixed(3),balance:+s.balance.toFixed(2),pocket:+(s.x-s.pocket).toFixed(3),shore:+s.shore.toFixed(3),worldZ:+(s.z+s.shore).toFixed(3),wavePower:+wavePower.toFixed(3)});}
 if(s.shore>(w.risk<.4?115:w.risk<.8?110:70)||s.pocket>w.length)finish(s,"Wave completed",true);
};
function snapshot(s){return {spot:s.w.name,board:s.b.name,mode:s.cfg.mode||"practice",controls:s.cfg.controls||"analog",duration:+s.rideTime.toFixed(2),score:Math.round(s.score),peakSpeed:+s.peakSpeed.toFixed(2),barrel:+s.bestBarrel.toFixed(2),moves:s.moves,powerTurns:s.powerTurns||0,flowPeak:+(s.flowPeak||0).toFixed(1),turnEnergy:+(s.turnEnergy||0).toFixed(2),shoreMeters:+(s.shoreDistance||0).toFixed(2),alongMeters:+(s.lineDistance||0).toFixed(2),cutbacks:s.cutbacks||0,backTime:+(s.backTime||0).toFixed(2),pumpEnergy:+(s.pumpEnergy||0).toFixed(2),pumps:s.pumps,pumpAttempts:s.pumpAttempts,outcome:s.reason||s.phase};}
return {spots,boards,create,tick,snapshot,clamp,profile,trimHeading,entrySpeed,stanceInfo};
})();
if(typeof module!=='undefined')module.exports=SurfEngine;
