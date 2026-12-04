/* Surf Arcade water lab: deterministic arcade rules; all constants are provisional. */
const SurfEngine = (function(){
const clamp=(x,a,b)=>Math.max(a,Math.min(b,x)), mix=(a,b,t)=>a+(b-a)*t;
const spots={doho:{name:"Doho / mellow point",h:1.6,width:11,peel:1.4,shoreSpeed:3.7,power:1.35,risk:.28,length:160,shoreLimit:166.5,reference:7,assist:.75,pocketWidth:15,grace:.8,window:2.6,dir:1},jetty:{name:"Jetties / beachbreak",h:3.2,width:14,peel:5.2,shoreSpeed:3.2,power:7.2,risk:.62,length:250,shoreLimit:128,reference:10,assist:.40,pocketWidth:10,grace:.5,window:1.6,dir:1},chopes:{name:"Chopes / heavy reef",h:5.5,width:13,peel:7.2,shoreSpeed:3.6,power:15.5,risk:1,length:280,shoreLimit:108,reference:12,assist:.12,pocketWidth:7,grace:.3,window:1,dir:-1}};
const boards={log:{name:"9'2 log",glide:1.24,fit:[1,.74,.42],turn:.65,hold:.72,volume:72,length:2.8,width:.57},fish:{name:"5'6 twin fish",glide:1.13,fit:[1,.85,.54],turn:1.12,hold:.74,volume:34,length:1.68,width:.53},short:{name:"6'0 thruster",glide:1,fit:[1,1,1],turn:1.18,hold:1,volume:30,length:1.83,width:.48},step:{name:"6'8 step-up",glide:.92,fit:[1,1,1],turn:.91,hold:1.3,volume:37,length:2.03,width:.49}};

const types={
 open:{label:"Open wall",height:1,power:1,peel:1,steep:1.4,mode:"spill",tube:0},
 flat:{label:"Flat section",height:.7,power:.4,peel:.6,steep:1.2,mode:"spill",tube:0},
 fast:{label:"Fast wall",height:1.05,power:1.2,peel:1.8,steep:1.8,mode:"spill",tube:0},
 bowl:{label:"Bowl",height:1.2,power:1.5,peel:.8,steep:1.9,mode:"spill",tube:0},
 crumble:{label:"Crumbling lip",height:.9,power:.85,peel:.9,steep:1.35,mode:"spill",tube:0},
 hollow:{label:"Hollow section",height:1.1,power:1.6,peel:1.15,steep:2.2,mode:"plunge",tube:2.6},
 shortclose:{label:"Short closeout",height:1.12,power:.85,peel:1.2,steep:1.9,mode:"closeout",tube:0},
 end:{label:"End closeout",height:1,power:.55,peel:1,steep:1.8,mode:"closeout",tube:0},
 reform:{label:"Reform",height:.62,power:.25,peel:.75,steep:1.2,mode:"spill",tube:0},
 double:{label:"Double-up",height:1.4,power:1.6,peel:1.25,steep:2.2,mode:"plunge",tube:1.8}
};
function wavePlan(w,seed=1,arcade=false,drill="trim"){
 let n=(Number(seed)>>>0)||1;const rnd=()=>{n=(Math.imul(n,1664525)+1013904223)>>>0;return n/4294967296;};
 const mix=w.risk<.4?(arcade&&!w.trimFirst?["open","bowl","crumble","open","reform"]:["open","flat","crumble","reform","open"]):w.risk<.8?["fast","bowl","crumble","shortclose","open","hollow"]:["fast","bowl","hollow","double","hollow"];
 const plan=[];let x=0,t=0;const duration=w.shoreLimit/w.shoreSpeed;
 function add(type,len){const d=types[type],speed=w.peel*(type==="fast"&&w.risk>.8?1.43:d.peel),seconds=len/speed;plan.push({...d,tube:arcade&&d.mode==="plunge"?d.tube+1.3:d.tube,type,start:x,end:x+len,t0:t,t1:t+seconds,speed});x+=len;t+=seconds;}
 if(arcade&&w.risk<.4&&!w.trimFirst){add("open",w.peel*8);add("bowl",w.peel*7);}else if(arcade&&drill==="barrel"&&w.risk>=.4){add("hollow",w.peel*7);add("open",w.peel*4);}else if(arcade&&w.risk>=.4){add(w.risk>.8?"hollow":"open",w.peel*6);add(w.risk>.8?"bowl":"hollow",w.peel*5);add("fast",w.peel*4);}else{add(w.risk>.8?"bowl":"open",w.peel*5);if(w.risk>=.4)add("fast",w.peel*(w.risk>.8?7:12));}
 while(t<duration-5){let type=mix[Math.floor(rnd()*mix.length)];let len=type==="shortclose"?8+rnd()*4:w.peel*(4+rnd()*4);add(type,len);}
 add("end",Math.max(10,w.peel*(duration-t+4)));return plan;
}
function sectionAt(s,x){let p=s.sections;return p.find(q=>x<q.end)||p[p.length-1];}
function breakTime(s,x){const q=sectionAt(s,x),f=clamp((x-q.start)/(q.end-q.start),0,1);return q.mode==="closeout"?q.t0+f*.4:q.t0+(x-q.start)/q.speed;}
function sampleBreak(s,x,z,t=s.rideTime){
 const q=sectionAt(s,x),age=t-breakTime(s,x),f=z/s.w.width;
 const tube=q.mode==="plunge"&&age>=0&&age<q.tube;
 let phase=age< -2.5?"unbroken":age<0?"feathering":tube?"tube":q.mode==="spill"&&age<2?"crumbling":"collapsed";
 let foam=phase==="feathering"?clamp((age+2.5)/2.5,0,1)*.12*(1-clamp(f*5,0,1)):phase==="crumbling"?clamp((age*.55-f)*3,0,1):phase==="collapsed"?clamp((1.5-f)*1.4,0,1)*Math.exp(-Math.max(0,age-4)*.12):0;
 if(f<-.12)foam*=clamp(1+(f+.12)*4,0,1);
 return {phase,foam,tube,age,section:q.type,label:q.label,throw:tube?Math.sin(Math.PI*clamp(age/q.tube,0,1)):0};
}
function sectionShape(s,x){const q=sectionAt(s,x),p=s.sections,index=p.indexOf(q),prev=p[Math.max(0,index-1)],f=clamp((x-q.start)/3,0,1),a=f*f*(3-2*f);return {height:mix(prev.height,q.height,a),power:mix(prev.power,q.power,a),steep:mix(prev.steep,q.steep,a)};}
function profile(s,x,z){const w=s.w,d=x-s.pocket,face=clamp(z/w.width,0,1),shape=sectionShape(s,x),b=sampleBreak(s,x,z);const arc=Math.pow(1-face,shape.steep),back=z<0?Math.exp(-Math.pow(z/(w.width*.55),2)):1;const shoulder=.55+.45*Math.exp(-Math.pow(Math.max(0,d-8)/Math.max(18,w.pocketWidth*2),2));return w.h*shape.height*arc*back*shoulder*(1-.35*b.foam);}
function sampleWave(s,x,z){const b=sampleBreak(s,x,z),shape=sectionShape(s,x),face=z/s.w.width;return {...b,height:profile(s,x,z),power:shape.power*Math.exp(-Math.pow((x-s.pocket-4)/s.w.pocketWidth,2))*clamp(1-Math.abs(face-.42)*.9,0,1)*(1-.85*b.foam),slope:(profile(s,x,z+.1)-profile(s,x,z-.1))/.2};}
function advance(s){const q=s.sections.find(v=>s.rideTime<v.t1)||s.sections[s.sections.length-1];s.pocket=q.start+clamp(s.rideTime-q.t0,0,q.t1-q.t0)*q.speed;s.peelNow=q.speed;s.shore=s.w.shoreSpeed*s.rideTime;}
function replay(cfg,inputs){const s=create(cfg);for(const i of inputs)tick(s,i,1/120);return s;}
function stanceInfo(stance,dir,heading=0){const goofy=stance==='goofy',chest=goofy?-1:1,frontFoot=goofy?'right':'left';return {frontFoot,backFoot:goofy?'left':'right',chest,frontside:chest*dir*Math.cos(heading)>0,joystick:goofy?'left':'right'};}
function trimHeading(w){return Math.atan2(w.shoreSpeed,w.peel+.25);}
function entrySpeed(w){return Math.hypot(w.peel+.25,w.shoreSpeed);}
function create(cfg={}){let w={...(spots[cfg.spot]||spots.doho)},b=boards[cfg.board]||boards.log;const scale=clamp(Number(cfg.scale)||1,.75,2);w.h*=scale;w.width*=scale;w.length*=scale;w.shoreLimit*=scale; b={...b,volume:b.volume*(cfg.volume||1),turn:b.turn*(cfg.turn||1),hold:b.hold*(cfg.hold||1),glide:b.glide*(cfg.volume||1)**.25};const practice=cfg.mode!=="classic",arcade=cfg.difficulty!=="technical";if(arcade){if(w.risk<.4){w.trimFirst=b.length>2.4;w.power=w.trimFirst?1.35:3.8;w.reference=w.trimFirst?7:9;w.width*=w.trimFirst?1:1.18;w.pocketWidth=15;}else if(w.risk>.8){w.power=11.5;w.reference=10.8;w.width*=1.18;w.pocketWidth=11;w.grace=.65;}}const barrelStart=arcade&&practice&&cfg.drill==="barrel"&&w.risk>=.4,sections=wavePlan(w,cfg.seed,arcade,practice?cfg.drill:"trim"),startTime=barrelStart?1.15:0,startPocket=barrelStart?sections[0].speed*startTime:0;return {w,b,cfg,arcade,sections,inputs:[],phase:practice?"ride":"out",t:0,rideTime:startTime,x:barrelStart?startPocket-2:practice?(cfg.drill==="cutback"?14:cfg.drill==="drop"?3:3):0,z:barrelStart?w.width*.31:practice?w.width*(cfg.drill==="cutback"?.76:cfg.drill==="drop"?.15:.42):18,v:barrelStart?Math.hypot(sections[0].speed,w.shoreSpeed):practice?(cfg.drill==="cutback"?Math.max(5,entrySpeed(w)):entrySpeed(w)+(arcade&&w.risk>=.4?1.15:0)):0,heading:barrelStart?Math.atan2(w.shoreSpeed,sections[0].speed):practice?(cfg.drill==="cutback"?trimHeading(w)*.85:trimHeading(w)):0,shore:w.shoreSpeed*startTime,shoreDistance:0,lineDistance:0,stamina:100,balance:100,score:0,peakSpeed:0,pocket:startPocket,compression:0,lastPump:false,lastAction:false,lastTurn:false,lastDuck:false,lastPop:false,turnDelay:0,duck:0,barrel:0,bestBarrel:0,moves:0,pumps:0,pumpAttempts:0,reason:"",message:practice?"Find the pocket":"Paddle out past the whitewater",msgTime:2,stall:0,lastSteer:0,combo:0,paddleSpeed:0,passed:0,attempts:0,air:0,lipCooldown:0};}
function say(s,m){s.message=m;s.msgTime=1.8;}
function finish(s,reason,win=false){s.phase=win?"done":"wipeout";s.reason=reason;s.score=Math.round(s.score);}
function tick(s,i,dt){dt=clamp(dt,0,.05);if(["done","wipeout"].includes(s.phase))return;if(s.cfg.record!==false)s.inputs.push({x:i.x||0,y:i.y||0,...(Number.isFinite(i.faceIntent)?{faceIntent:i.faceIntent}:{}),...(i.snap?{snap:true}:{}),action:!!i.action,rail:!!i.rail,paddle:!!i.paddle,turn:!!i.turn,pop:!!i.pop,duck:!!i.duck});s.t+=dt;s.msgTime=Math.max(0,s.msgTime-dt);s.turnDelay=Math.max(0,s.turnDelay-dt);s.lipCooldown=Math.max(0,s.lipCooldown-dt);const w=s.w,b=s.b, sx=clamp(i.x||0,-1,1),sy=clamp(i.y||0,-1,1);
const turn=!!i.turn&&!s.lastTurn,duck=!!i.duck&&!s.lastDuck,pop=!!i.pop&&!s.lastPop,action=!!i.action&&!s.lastAction,pump=!!i.pump;
s.lastTurn=!!i.turn;s.lastDuck=!!i.duck;s.lastPop=!!i.pop;s.lastAction=!!i.action;
if(s.phase==="out"||s.phase==="ready"||s.phase==="catch"){
const phase=s.phase,swim=(i.paddle?2.5:0)*b.glide*(.65+s.stamina/280);
s.duck=Math.max(0,s.duck-dt);if(duck&&phase==="out"&&s.duck===0){s.duck=.9;s.stamina=Math.max(0,s.stamina-6-b.volume*.075);say(s,"Duck dive");}
if(phase==="out"){s.x=clamp(s.x+sx*w.dir*dt*3,-12,12);s.z=Math.max(0,s.z-(swim+Math.max(0,-sy)*.7)*dt);s.stamina=clamp(s.stamina+(i.paddle?-2:3)*dt,0,100);const elapsed=s.t%5;if(elapsed<dt&&s.z>2){s.passed++;if(s.duck<=0){s.z+=2+w.risk*4;s.stamina=Math.max(0,s.stamina-10);say(s,"Whitewater pushed you back");}else say(s,"Through the set");}if(s.z<=1){s.phase="ready";s.z=0;say(s,"Lineup reached — TURN when ready");}}
else if(phase==="ready"){s.x=clamp(s.x+sx*dt*3,-12,12);s.stamina=Math.min(100,s.stamina+dt*5);if(turn){s.phase="catch";s.attempts++;s.catchTime=0;s.paddleSpeed=0;say(s,"Paddle into the wave");}}
else {s.catchTime+=dt;s.x=clamp(s.x+sx*w.dir*dt*2,-12,12);s.paddleSpeed=clamp(s.paddleSpeed+(i.paddle?3*b.glide:-2)*dt,0,6);s.stamina=clamp(s.stamina+(i.paddle?-4:1)*dt,0,100);const window=w.window*(.8+b.volume/150),timing=Math.abs(s.catchTime-3.2);if(pop){if(timing<window*.5&&Math.abs(s.x)<(3.8-w.risk*1.8)&&s.paddleSpeed>2.4+w.risk*.6){s.phase="ride";s.rideTime=0;s.x=3;s.z=w.width*.36;s.v=entrySpeed(w)+(s.arcade&&w.risk>=.4?1.15:0);s.heading=trimHeading(w);s.balance=100;say(s,"Clean takeoff");}else if(timing>window*.5&&s.catchTime<3.2){say(s,"Too early — keep paddling");}else finish(s,"Missed takeoff");}else if(s.catchTime>3.2+window*.5)finish(s,"Wave passed you");}
return;}
return ride(s,i,dt,w,b,sx,sy,action,say,finish);
}
const ride = function(s,i,dt,w,b,sx,sy,action,say,finish){
 const clamp=(v,a,b)=>Math.max(a,Math.min(b,v)), blend=(a,b,t)=>a+(b-a)*t, smooth=(a,b,v)=>{let t=clamp((v-a)/(b-a),0,1);return t*t*(3-2*t);}, wrap=a=>Math.atan2(Math.sin(a),Math.cos(a));
 const arcade=s.arcade,g=arcade?(w.risk>.8?4.2:5.4):9.8,maxSpeed=arcade?16:13;
 if(s.energy==null){s.energy=.5*s.v*s.v+g*profile(s,s.x,s.z);s.omega=0;s.pitch=0;s.roll=0;s.steer=0;s.weight=0;s.pumpState=null;s.pumpCooldown=0;s.cutbacks=0;s.arc=0;s.backTime=0;s.returning=false;s.riskTime=0;s.slip=0;s.pumpEnergy=0;s.boost=0;s.boostWork=0;s.boostLeft=0;s.pumpHeld=0;s.trace=[];s.traceClock=0;s.lastTravel=s.x;s.compression=.35;s.flow=0;s.lean=0;s.powerTurn=null;s.turnBoostLeft=0;s.turnBoostWork=0;s.powerTurns=0;s.turnEnergy=0;s.flowPeak=0;s.flowDebt=0;s.turnVisual=0;s.turnSide=0;s.walkPos=2;s.walkTarget=2;s.walkHold=0;s.walkDirection=0;s.walking=0;s.recalibrate=0;s.sequencePhase="";}
 const oldH=profile(s,s.x,s.z),oldX=s.x,oldZ=s.z,oldHeading=s.heading,oldRel=s.x-s.pocket;
 s.rideTime+=dt;advance(s);
 const rel=s.x-s.pocket, face=s.z/w.width,mode=s.cfg.controls||"analog", assisted=mode==="assist",responsive=mode==="direct",baseline=mode==="wave";
 const faceIntent=arcade&&Number.isFinite(i.faceIntent)?clamp(i.faceIntent,-1,1):null,gestureLine=faceIntent!==null;const desiredFace=gestureLine?mix(.17,.81,(faceIntent+1)/2):.44;
 const rawX=sx,rawY=sy; if(s.powerTurn){sx=0;sy=s.sequencePhase==="commit"||s.sequencePhase==="arc"?.8:-.3;}
 const targetSteer=gestureLine&&!s.powerTurn?clamp(wrap(Math.asin(clamp((w.shoreSpeed+(desiredFace-face)*w.width*1.6)/Math.max(s.v,3),-.94,.94))-s.heading)*1.7,-1,1):baseline?clamp(wrap(trimHeading(w)+sy*1.05-s.heading)*1.7,-1,1):-sx*w.dir;
 const targetWeight=baseline?clamp(Math.sin(s.heading)*.8,-1,1):sy;
 const longboard=b.length>2.4;
 if(longboard){const dir=sy>.55?-1:sy<-.55?1:0;if(dir!==s.walkDirection){s.walkHold=0;s.walkDirection=dir;}s.walkHold=dir?s.walkHold+dt:0;if(s.walking>0){s.walking=Math.max(0,s.walking-dt);s.walkPos=blend(s.walkFrom,s.walkTarget,1-s.walking/.4);}else if(dir&&s.walkHold>=.3&&s.walkTarget+dir>=0&&s.walkTarget+dir<=4){s.walkFrom=s.walkPos;s.walkTarget+=dir;s.walking=.4;s.walkHold=0;}if(s.walkTarget===4&&s.walkPos>3.85){const secure=face>.18&&face<.65&&rel>-1&&rel<w.pocketWidth*.72;if(secure){s.score+=dt*8;s.noseRisk=0;}else{s.noseRisk=(s.noseRisk||0)+dt;if(s.noseRisk>1){s.balance=Math.max(0,s.balance-dt*80);if(s.msgTime<.2)say(s,"NOSE UNSTABLE — step back");}}}else s.noseRisk=0;}
 s.steer=blend(s.steer,targetSteer,1-Math.exp(-dt*(responsive?20:13)));
 s.weight=blend(s.weight,targetWeight,1-Math.exp(-dt*12));
 const rear=Math.max(0,s.weight),front=Math.max(0,-s.weight);
 const leanTarget=s.steer; const opposing=s.lean*leanTarget<0; s.lean=blend(s.lean,leanTarget,1-Math.exp(-dt*(opposing?13:Math.abs(leanTarget)<.05?13:8)));
 s.compression=blend(s.compression,clamp(.30+rear*.48+Math.abs(s.lean)*.22-front*.18,0,1),1-Math.exp(-dt*9));
 const grip=(7+8*b.hold)*(arcade?(w.risk>.8?1.75:1.45):1)*(1+.45*rear)*(i.rail?1.18:1);
 const walkTurn=longboard?mix(1.3,.4,clamp(s.walkPos/4,0,1)):1;const maxOmega=Math.min((responsive?2.9:2.25)*(arcade?1.16:1)*b.turn*(1+.28*rear)*walkTurn,grip/Math.max(s.v,2.8));
 let omegaTarget=Math.sign(s.lean)*Math.pow(Math.abs(s.lean),1.45)*maxOmega;
 const assist=clamp((s.cfg.assist??1)*(arcade?Math.max(w.assist,.72):w.assist)*(b.length>2.4?1.25:1)*(assisted?1.35:1),0,1);s.recalibrate=Math.max(0,s.recalibrate-dt);s.assistCorrection=0;if(Math.abs(sx)<.08&&Math.abs(s.steer)<.12&&Math.cos(s.heading)>0&&!s.powerTurn&&face>(arcade?-.32:-.1)&&face<1.65){const desired=Math.asin(clamp((w.shoreSpeed+((arcade&&sampleBreak(s,s.x,s.z).tube?.32:.45)-face)*(arcade?6:3.5))/Math.max(s.v,w.shoreSpeed+.02),arcade?-.6:.15,.999));s.assistCorrection=clamp(wrap(desired-s.heading)*(arcade?5:3),arcade?-2.2:-1.1,arcade?2.2:1.1)*assist;omegaTarget+=s.assistCorrection;}if(s.recalibrate>0&&Math.abs(sx)<.1&&Math.cos(s.heading)>0){const desired=Math.asin(clamp((w.shoreSpeed+(.45-face)*4)/Math.max(s.v,w.shoreSpeed+.02),.15,.999));omegaTarget=clamp(wrap(desired-s.heading)*4,-1.6,1.6);s.sequencePhase="recalibrate";}else if(!s.powerTurn)s.sequencePhase="";
 if(s.powerTurn){const p=s.powerTurn,elapsed=s.rideTime-p.start;let target=p.target;
 if(p.gesture){const f=clamp(elapsed/p.duration,0,1);s.sequencePhase=f<.18?"commit":f<.54?"arc":f<.72?"apex":"exit";s.turnVisual=Math.sin(Math.PI*f)*.95;target=f<.72?p.target:Math.asin(clamp((w.shoreSpeed+(.52-face)*4)/Math.max(s.v,w.shoreSpeed+.02),-.4,.94));}
 else if(elapsed<.15){s.sequencePhase="commit";s.turnVisual=elapsed/.15*.5;target=p.initial;}
 else if(elapsed<.66){s.sequencePhase="arc";s.turnVisual=.5+.5*Math.sin((elapsed-.15)/.51*Math.PI*.5);}
 else if(elapsed<.88){s.sequencePhase="apex";s.turnVisual=1;}
 else{s.sequencePhase="exit";s.turnVisual=clamp((p.duration-elapsed)/(p.duration-.88),0,1);target=Math.asin(clamp((w.shoreSpeed+(.45-face)*5)/Math.max(s.v,w.shoreSpeed+.02),.15,.999));}
 const remaining=wrap(target-s.heading),limit=maxOmega*(p.gesture?2.2:s.sequencePhase==="exit"?3:1+.55*s.turnVisual);omegaTarget=clamp(remaining*(s.sequencePhase==="exit"?8:5),-limit,limit);s.turnSide=p.side;
 }
 s.omega=blend(s.omega,omegaTarget,1-Math.exp(-dt/(responsive?.075:assisted?.105:.15/b.turn)));
 s.heading=wrap(s.heading+s.omega*dt);
 const load=Math.abs(s.v*s.omega),rail=clamp(load/Math.max(grip,1),0,1);
 s.roll=blend(s.roll,(-s.lean*.40+s.omega*w.dir*.12),1-Math.exp(-dt*10));s.pitch=blend(s.pitch,s.weight*.21,1-Math.exp(-dt*10));
 const local=sampleWave(s,s.x,s.z);s.section=local.section;s.breakPhase=local.phase;s.foam=local.foam;s.railLoad=rail;const pocketWidth=w.pocketWidth;
 const pocketPower=Math.exp(-Math.pow((rel-4)/pocketWidth,2)),facePower=clamp(1-Math.abs(face-.42)*.9,.15,1);
 const fade=clamp((w.shoreLimit-s.shore)/15,0,1);const trimCarry=w.risk<.4&&b.length>2.4&&face>-.02&&face<.95&&local.foam<.8?Math.max(0,(w.shoreSpeed*1.12-s.v)*3.0):0;const rawFit=b.fit[w.risk<.4?0:w.risk<.8?1:2],boardFit=arcade?mix(rawFit,1,.55):rawFit;const contact=face>-.22&&face<1.28&&local.foam<.85;const trimGoal=Math.hypot(s.peelNow||w.peel,w.shoreSpeed)+(w.risk<.4?(arcade&&!longboard?2.4:.4):1.0);const cleanCarry=arcade&&contact&&Math.cos(s.heading)>.12?Math.max(0,trimGoal-s.v)*s.v*(.65+(s.cfg.assist??1)*.6)*Math.max(.35,boardFit):0;const wavePower=((face<1?w.power*local.power*b.glide*boardFit+.32+trimCarry:0)+cleanCarry)*fade;
 s.stallHold=sy>.55?(s.stallHold||0)+dt:0;const stallDrag=1+clamp((s.stallHold-.3)/.5,0,1)*1.65;const walkDrag=longboard?1-.18*clamp((s.walkPos-2)/2,0,1):1;const drag=((arcade?.009:.021)/b.glide+(arcade?.002:.005)*rail/b.hold)*s.v**3*stallDrag*walkDrag+local.foam*s.v*(w.risk<.4?.10:arcade?.32:.45+w.risk);
 const reference=w.reference+(arcade&&w.risk>=.4?3:0);
 const speedFlow=clamp(s.v/reference,0,1); const flowTarget=clamp(speedFlow*76+Math.abs(s.lean)*speedFlow*24+(longboard?Math.max(0,s.walkPos-2)*10:0),0,100)*clamp(pocketPower*1.6,.20,1)*clamp(s.balance/65,0,1);
 s.flowDebt=Math.max(0,s.flowDebt-dt*13);s.flow=blend(s.flow,Math.max(0,flowTarget-s.flowDebt),1-Math.exp(-dt*(flowTarget>s.flow?2.6:4.0)));s.flowPeak=Math.max(s.flowPeak,s.flow);
 if(i.snap&&arcade&&!s.powerTurn&&s.lipCooldown<=0&&!longboard&&s.v>3.2&&face<.52&&face>-.12&&local.foam<.75&&s.balance>20){const target=1.18,charge=clamp(s.v/reference,0,1)*100;s.powerTurn={start:s.rideTime,duration:.72,side:Math.sign(wrap(target-s.heading))||1,target,charge,initial:s.heading,kind:"SNAP BACK",maxArc:0,gesture:true};s.lipCooldown=.95;s.recalibrate=0;say(s,"SNAP BACK");}
 else if(action&&!s.powerTurn&&s.recalibrate<=0&&s.lipCooldown<=0){if(longboard){say(s,"CROSS-STEP — hold forward or back");}else if(s.flow>=(arcade?30:44)&&s.v>2.8&&face>(arcade?-.04:.10)&&face<1.15&&pocketPower>(arcade?.035:.12)&&s.balance>30&&local.foam<(arcade?.72:.55)){const kind=rel>w.pocketWidth*.7?"ROUNDHOUSE CUTBACK":face>.66?"BOTTOM TURN":face<.35&&local.section==="shortclose"?"FLOATER":face<.4?"TOP TURN":"POWER CARVE";const charge=s.flow;let target=kind==="BOTTOM TURN"?-.35:kind==="TOP TURN"||kind==="FLOATER"?1.15:kind==="ROUNDHOUSE CUTBACK"?2.4:s.heading+(Math.abs(targetSteer)>.18?Math.sign(targetSteer):Math.sign(wrap(trimHeading(w)-s.heading))||1)*(.65+charge*.009);const sign=Math.sign(wrap(target-s.heading))||1;s.powerTurn={start:s.rideTime,duration:1.59,side:sign,target:wrap(target),charge,initial:s.heading,kind,maxArc:0};s.flowDebt=Math.min(95,s.flowDebt+(arcade?30:42));s.flow=Math.max(0,s.flow-(arcade?30:42));s.lipCooldown=arcade?1.8:2.4;say(s,kind);}else say(s,"BUILD FLOW — find a clean section");}
 if(s.powerTurn){const p=s.powerTurn;p.maxArc=Math.max(p.maxArc,Math.abs(wrap(s.heading-p.initial)));const closed=local.foam>.82&&local.phase==="collapsed";if(closed||s.rideTime-p.start>=p.duration){s.powerTurn=null;s.turnVisual=0;s.recalibrate=p.gesture?.35:1;s.sequencePhase="recalibrate";if(!closed&&p.maxArc>(arcade?.22:.35)&&s.balance>25&&face>(arcade?-.12:.04)&&face<1.3&&rel>-w.pocketWidth*(arcade?1.4:.5)){const delta=Math.min(Math.max(0,reference+(arcade?1.3:.8)-s.v),(arcade?1.5:.7)+p.charge*.017);s.turnBoostWork=.5*((s.v+delta)**2-s.v**2);s.turnBoostLeft=.30;s.boost=1;s.powerTurns++;s.moves++;s.score+=Math.round(35+p.charge);say(s,"TURN RELEASE — BOOST");}else say(s,"RECONNECT — recover");}}

 if(s.turnBoostLeft>0){const slice=Math.min(dt,s.turnBoostLeft),work=s.turnBoostWork*slice/Math.max(s.turnBoostLeft,.0001);s.energy+=work;s.turnEnergy+=work;s.turnBoostWork-=work;s.turnBoostLeft-=slice;}
 s.energy+=(wavePower-drag-(i.rail?1.3:0)-rear*.65-front*Math.max(0,-face)*2)*dt;
 // Arcade pump: intentional nose-up load followed by a forward press. No turn required.
 s.pumpCooldown=Math.max(0,s.pumpCooldown-dt);
 s.boost=Math.max(0,s.boost-dt*1.6);
 const pumpInput=s.powerTurn||gestureLine?0:-rawY;if(gestureLine)s.pumpState=null;
 if(pumpInput<(arcade?-.32:-.55)&&(arcade||s.pumpCooldown<=0)){if(!s.pumpState)s.pumpState={t:s.rideTime,held:0};s.pumpState.held+=dt;}
 if(s.pumpState){const p=s.pumpState,age=s.rideTime-p.t;
 if(pumpInput>(arcade?.32:.55)||age>(arcade?2.1:1.65)){s.pumpAttempts++;
 if(pumpInput>(arcade?.32:.55)&&p.held>=(arcade?.065:.14)&&age<=(arcade?2.1:1.65)&&(!arcade||s.pumpCooldown<=.08)&&s.v>(arcade?.35:1.4)&&face>(arcade?-.25:-.03)&&face<(arcade?1.45:1.08)&&pocketPower>(arcade?.015:.10)&&s.balance>15){
 const factor=b.length>2.4?.70:b.turn>1.05?1.12:1;
 const cap=reference;
 const delta=Math.min(Math.max(0,cap-s.v),(arcade?3.4:1.55)*factor*((arcade?.85:.65)+(arcade?.15:.35)*pocketPower));s.lastPumpGain=delta;
 const work=.5*((s.v+delta)**2-s.v**2);
 if(work>.05){s.pumpReject="";s.boostWork=work;s.boostLeft=arcade?.15:.22;s.boost=1;s.pumps++;say(s,"PUMP BOOST");}
 s.pumpCooldown=arcade?.30:.46;
 }else if(arcade&&pumpInput>.32){s.pumpReject=s.pumpCooldown>.08?"Recovering":p.held<.065?"Hold back briefly":"Outside rideable face";}s.pumpState=null;}}
 if(s.boostLeft>0){const slice=Math.min(dt,s.boostLeft),work=s.boostWork*slice/Math.max(s.boostLeft,.0001);s.energy+=work;s.pumpEnergy+=work;s.boostWork-=work;s.boostLeft-=slice;}
 // Resolve height and energy together. Position can travel in either down-line direction.
 let v0=Math.sqrt(Math.max(0,2*(s.energy-g*oldH)));v0=Math.min(v0,maxSpeed);
 let dx=v0*Math.cos(s.heading),dz=v0*Math.sin(s.heading)-w.shoreSpeed;
 // Soft wave attachment, disabled by deliberate steering or reverse travel.
 s.carry=0;
 if(arcade&&Math.cos(s.heading)>.12&&face>-.37&&face<1.45&&!s.powerTurn){
 const a=clamp(s.cfg.assist??1,0,1)*Math.pow(1-Math.abs(rawX),2)*clamp(1-Math.abs(s.lean),0,1);
 const section=sectionAt(s,s.pocket+2),hollow=section.mode==="plunge";
 const ideal=hollow?-2:4+Math.max(0,v0-Math.hypot(s.peelNow||w.peel,w.shoreSpeed))*(w.risk<.4&&!longboard?.85:.55),idealFace=gestureLine?desiredFace:hollow?.32:.44,peel=s.peelNow||w.peel;
 const targetAlong=peel+clamp((ideal-rel)*.9,-5,5);
 const targetFace=clamp((idealFace-face)*w.width*1.35,-5,5);
 const gain=gestureLine?clamp(s.cfg.assist??1,0,1)*.85:a*(w.risk<.4?(longboard?.85:.80):.80);const surge=hollow?0:Math.min(2.5,(s.boost||0)*2.5);const lateralGain=gain*(1-(s.boost||0)*.32);
 dx+=clamp((targetAlong+surge-dx)*lateralGain,-7,7);dz+=clamp((targetFace-dz)*gain,-5,5);s.carry=gain;
 }
 let nx=s.x+dx*dt,nz=s.z+dz*dt;
 let nh=profile(s,nx,nz),available=s.energy-g*nh;
 if(available<.12&&nh>oldH){let frac=clamp((s.energy-g*oldH-.12)/(g*(nh-oldH)),0,1);nx=blend(s.x,nx,frac);nz=blend(s.z,nz,frac);nh=profile(s,nx,nz);}
 s.lineDistance+=Math.abs(nx-s.x);s.shoreDistance+=nz-s.z+w.shoreSpeed*dt;s.x=nx;s.z=nz;s.v=Math.sqrt(Math.max(0,2*(s.energy-g*nh)));if(s.v>maxSpeed){s.v=maxSpeed;s.energy=g*nh+.5*maxSpeed*maxSpeed;}
 s.slip=clamp((load-grip*.86)/Math.max(1,grip),0,1);
 if(Math.cos(s.heading)<-.1){s.backTime+=dt;if(!s.returning){s.returning=true;s.returnStart=oldRel;s.returnX=oldX;s.returnMinX=s.x;s.returnMinRel=s.x-s.pocket;s.returnTime=0;}s.returnTime+=dt;}
 if(s.returning){s.returnMinX=Math.min(s.returnMinX,s.x);s.returnMinRel=Math.min(s.returnMinRel,s.x-s.pocket);if(Math.cos(s.heading)>.35){if(s.returnX-s.returnMinX>1.0&&s.returnStart-s.returnMinRel>2.5&&s.returnTime>.25&&s.rideTime-(s.lastCutback||-10)>2){s.cutbacks++;s.moves++;s.score+=65;s.lastCutback=s.rideTime;say(s,"Cutback — back to the pocket");}s.returning=false;}}
 s.arc+=Math.abs(wrap(s.heading-oldHeading));
 const high=s.z<.06*w.width,low=s.z>1.0*w.width,barrel=local.tube&&face>(arcade?.09:.14)&&face<(arcade?.68:.62);
 let risk=s.slip*35*w.risk+(high&&local.phase==="tube"?18+26*w.risk:0)+(low&&w.risk>.8?8:0)+(barrel&&!i.rail?(arcade?4:12)/b.hold:0)+local.foam*(local.phase==="crumbling"?6+12*w.risk:8+30*w.risk);
 if(local.foam>.7&&w.risk>.8)risk+=arcade?5:12;
 if(barrel){s.barrel+=dt;s.bestBarrel=Math.max(s.bestBarrel,s.barrel);s.score+=dt*14;}else s.barrel=0;
 if(arcade&&w.risk>.8)risk*=.78;s.balance=clamp(s.balance+(s.recalibrate>0?Math.max(0,7-risk):7-risk)*dt,0,100);
 const lip=s.z<-(arcade?.37:.15)*w.width;const fail=lip?"Over the lip":s.z>w.width*2?"Lost the wave":local.foam>(arcade?.85:.70)&&rel<-w.pocketWidth*(arcade?2:1)*(local.section==="fast"||local.phase==="collapsed"?(w.risk>.8?.50:.34):1.15)&&w.risk>.4?"Caught by whitewater":s.balance<5?"Caught rail":null;
 s.riskTime=fail?s.riskTime+dt:Math.max(0,s.riskTime-dt*3);
 if(fail&&s.riskTime>.14&&s.msgTime<.2)say(s,fail+" — recover!");
 if(fail&&s.riskTime>(fail==="Lost the wave"?1.5:fail==="Over the lip"&&local.phase!=="tube"?(arcade?1.4:.8):w.grace+(arcade?.85:0))){finish(s,fail==="Over the lip"&&s.balance>30&&local.phase!=="tube"?"Kicked out":fail,fail==="Over the lip"&&s.balance>30&&local.phase!=="tube");return;}
 s.stall=s.v<1.3?s.stall+dt:Math.max(0,s.stall-dt*2);
 if(s.stall>(arcade?4:2.6)){finish(s,"Stalled on the face");return;}

 s.peakSpeed=Math.max(s.peakSpeed,s.v);s.score+=dt*(1+4*pocketPower+rail*1.8);
 s.traceClock+=dt;if(s.traceClock>=.099){s.traceClock=0;s.trace.push({sequence:s.sequencePhase,walk:+(s.walkPos||0).toFixed(2),t:+s.rideTime.toFixed(2),x:+s.x.toFixed(3),z:+s.z.toFixed(3),heading:+s.heading.toFixed(3),omega:+s.omega.toFixed(3),speed:+s.v.toFixed(3),energy:+s.energy.toFixed(3),pitch:+s.pitch.toFixed(3),roll:+s.roll.toFixed(3),weight:+s.weight.toFixed(3),steer:+s.steer.toFixed(3),pumpEnergy:+s.pumpEnergy.toFixed(3),boost:+s.boost.toFixed(3),flow:+s.flow.toFixed(2),lean:+s.lean.toFixed(3),turnVisual:+s.turnVisual.toFixed(3),turnEnergy:+s.turnEnergy.toFixed(3),balance:+s.balance.toFixed(2),pocket:+(s.x-s.pocket).toFixed(3),shore:+s.shore.toFixed(3),worldZ:+(s.z+s.shore).toFixed(3),pumpCooldown:+s.pumpCooldown.toFixed(3),pumpGain:+(s.lastPumpGain||0).toFixed(2),wavePower:+wavePower.toFixed(3),inputX:rawX,inputY:rawY,faceIntent:gestureLine?faceIntent:null,snap:!!i.snap,action:!!i.action,railInput:!!i.rail,section:local.section,breakPhase:local.phase,foam:+local.foam.toFixed(3),assist:+s.assistCorrection.toFixed(3),turnRadius:Math.abs(s.omega)>.01?+(s.v/Math.abs(s.omega)).toFixed(2):null});}
 if(local.section==="end"&&local.phase==="collapsed"&&local.foam>.5){finish(s,"End closeout",true);return;}if(s.shore>w.shoreLimit||s.pocket>w.length)finish(s,"Wave completed",true);
};
function snapshot(s){return {spot:s.w.name,board:s.b.name,mode:s.cfg.mode||"practice",controls:s.cfg.controls||"analog",difficulty:s.arcade?"arcade":"technical",duration:+s.rideTime.toFixed(2),score:Math.round(s.score),peakSpeed:+s.peakSpeed.toFixed(2),barrel:+s.bestBarrel.toFixed(2),moves:s.moves,powerTurns:s.powerTurns||0,flowPeak:+(s.flowPeak||0).toFixed(1),turnEnergy:+(s.turnEnergy||0).toFixed(2),shoreMeters:+(s.shoreDistance||0).toFixed(2),alongMeters:+(s.lineDistance||0).toFixed(2),cutbacks:s.cutbacks||0,backTime:+(s.backTime||0).toFixed(2),pumpEnergy:+(s.pumpEnergy||0).toFixed(2),pumps:s.pumps,pumpAttempts:s.pumpAttempts,outcome:s.reason||s.phase};}
return {spots,boards,create,tick,snapshot,clamp,profile,trimHeading,entrySpeed,stanceInfo,wavePlan,sectionAt,breakTime,sampleBreak,sampleWave,replay};
})();
if(typeof module!=='undefined')module.exports=SurfEngine;
