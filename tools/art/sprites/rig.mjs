// Copy of reference/rig-preview.js (frozen) as an ES module. Changes: skeleton and mixPose are exported; opt-in pose
// fields fa/ba (ankle targets), kf (front knee hint), board {at,th,pi,ro} (board apart from the body), show (groups
// to keep), clip (hide below a line). A pose without those fields renders exactly as the reference.
const G2=(function(){
const INK='#1A1F3A',D=Math.PI/180;
const RAMP={skinLight:['#FFE9A3','#F2C58A','#C98860'],skinTan:['#F2C58A','#C98860','#8A5A3A'],skinDeep:['#B07A4E','#7A4638','#4E2A2A'],
hairBrown:['#8A5A2E','#3A2416','#2B1A14'],hairBlond:['#FFE9A3','#FCD265','#C9953A'],hairBlack:['#48506F','#2C324E','#1A1F3A'],
pink:['#FF8FA3','#FF5D7A','#B8407A'],violet:['#B8407A','#7B2B7F','#4A1A6B'],teal:['#BFF3E0','#63D6C0','#2BB3A6'],gold:['#FFE9A3','#FCD265','#F79A4B'],
coral:['#F2A19A','#E8615F','#B8407A'],orange:['#FCD265','#F79A4B','#E8615F'],navy:['#48506F','#2C324E','#1A1F3A'],
deck:['#FAF4E6','#F7EFE2','#ACA8A9'],pad:['#48506F','#2C324E','#1A1F3A'],bottom:['#F7EFE2','#D8D2CC','#ACA8A9']};
const LOOK={skin:'skinLight',hair:'mop',hairCol:'hairBrown',shorts:'long',shortsCol:'pink',suit:null,suitCol:'navy',panelCol:'coral',gfx:'stripe',gfxCol:'coral',gfx2Col:'navy'};
const LAYER={skin:'body (skin)',hair:'hair',shorts:'boardshorts',suit:'wetsuit',panel:'wetsuit',deck:'board',gfx:'board',gfx2:'board',pad:'board',bottom:'board',ink:'outline',fx:'spray',shadow:'shadow'};
function color(code,look){const[p,t]=code.split(':');if(p==='ink')return INK;if(p==='fx')return+t?'#BFF3E0':'#F4FFF9';if(p==='shadow')return'#123A58';
 const k={skin:look.skin,hair:look.hairCol,shorts:look.shortsCol,suit:look.suitCol,panel:look.panelCol,gfx:look.gfxCol,gfx2:look.gfx2Col}[p]||p;return RAMP[k][+t]}
const V={a:(p,q)=>p.map((v,i)=>v+q[i]),s:(p,q)=>p.map((v,i)=>v-q[i]),m:(p,k)=>p.map(v=>v*k),d:(p,q)=>p.reduce((t,v,i)=>t+v*q[i],0),l:p=>Math.hypot(...p),n:p=>{const L=Math.hypot(...p)||1;return p.map(v=>v/L)},mix:(p,q,t)=>p.map((v,i)=>v+(q[i]-v)*t)};
// SPRITE_VIEW=side renders the same poses for the side-on camera (owner 2026-12-20: side view, slight down-the-line angle).
const SIDE=typeof process!=="undefined"&&process.env.SPRITE_VIEW==="side",AZ=SIDE?1.35:.25,EL=SIDE?.3:.56,CE=Math.cos(EL),SE=Math.sin(EL);
// Side view: the face rises toward the wave (-X), so the stance's ground is tilted by FT before the camera sees it.
const FT=SIDE?.5:0,CF=Math.cos(FT),SF=Math.sin(FT),tilt=w=>FT?[w[0]*CF+w[2]*SF,w[1],w[2]*CF-w[0]*SF]:w;
const view=w0=>{const w=tilt(w0),xr=w[0]*Math.cos(AZ)+w[1]*Math.sin(AZ),dp=-w[0]*Math.sin(AZ)+w[1]*Math.cos(AZ);return[xr,-(w[2]*CE+dp*SE),dp*CE-w[2]*SE]};
// Poses: stance space, units of body height. X toward nose, Y toward toes, Z up. Board: th = heading toward the wave, pi = nose up, ro = bank toward the wave (deg).
const POSES={
trimFS:{th:8,pi:0,ro:-6,P:[-.02,.05,.39],hy:-10,sp:[.06,.12,1],sw:-25,st:0,hf:[.36,.2,.5],hb:[-.3,.22,.42],lk:[1,.35,.05],fx:'trail'},
trimBS:{th:8,pi:0,ro:-6,P:[-.02,-.04,.39],hy:-8,sp:[.08,.05,1],sw:-20,st:0,hf:[.4,-.05,.52],hb:[-.3,.12,.45],lk:[1,-.3,.05],fx:'trail'},
bottomFS:{th:35,pi:6,ro:28,P:[-.02,.04,.28],hy:-5,sp:[.22,.06,1],sw:-10,st:.15,hf:[.42,.3,.68],hb:[-.2,.36,.1],lk:[.7,.55,.45],fx:'trail'},
bottomBS:{th:35,pi:6,ro:28,P:[-.05,-.05,.29],hy:-15,sp:[.3,.02,1],sw:-45,st:0,hf:[.4,-.28,.5],hb:[-.32,.1,.28],lk:[.55,-.75,.35],fx:'trail'},
topFS:{th:50,pi:45,ro:-15,P:[.1,-.05,.4],hy:-25,sp:[.05,-.18,.95],sw:-65,st:-.1,hf:[.15,-.42,.52],hb:[-.36,-.2,.78],lk:[.35,-.9,-.25],fx:'fan'},
topBS:{th:50,pi:45,ro:-15,P:[.1,.05,.4],hy:15,sp:[.12,.18,.95],sw:30,st:-.2,hf:[.38,.36,.34],hb:[-.36,0,.82],lk:[.45,.85,-.25],fx:'fan'},
airFS:{th:35,pi:30,ro:-20,P:[0,.06,.25],hy:-10,sp:[.15,.22,.95],sw:-15,st:0,hf:[.36,-.08,.62],hb:[-.04,.15,.03],lk:[.7,.5,-.3],lift:.45},
airBS:{th:35,pi:30,ro:-20,P:[0,.05,.25],hy:-10,sp:[.2,.2,.95],sw:-30,st:0,hf:[.1,.15,.03],hb:[-.3,-.2,.6],lk:[.5,-.75,-.3],lift:.45},
barrelFS:{th:4,pi:0,ro:-22,P:[-.04,.07,.22],hy:0,sp:[.5,.15,.8],sw:-20,st:0,hf:[.4,.14,.3],hb:[-.2,-.14,.02],lk:[1,.1,.1],fx:'trail'},
barrelBS:{th:4,pi:0,ro:-22,P:[-.02,.03,.2],hy:10,sp:[.55,.2,.75],sw:5,st:0,hf:[.34,-.3,.28],hb:[.06,.15,.03],lk:[1,-.2,.1],kb:[-.2,.4,-1],fx:'trail'}};
// Frontside snap keyframes [frame, pose, h on face]
const SNAP=[[0,{th:40,pi:12,ro:20,P:[-.02,.08,.36],hy:-5,sp:[.2,.22,.95],sw:-15,st:.05,hf:[.4,.28,.6],hb:[-.3,.3,.35],lk:[.6,.6,.45]},.42],
[3,{th:65,pi:28,ro:12,P:[-.02,.08,.26],hy:0,sp:[.3,.25,.9],sw:5,st:.05,hf:[.34,.3,.42],hb:[-.36,.22,.3],lk:[.5,.6,.6]},.74],
[5,{th:82,pi:48,ro:0,P:[.04,.02,.33],hy:-10,sp:[.2,.05,.97],sw:-25,st:0,hf:[.3,.05,.6],hb:[-.35,.1,.5],lk:[.3,-.2,.3]},.97],
[7,{th:35,pi:35,ro:-30,P:[.1,-.05,.41],hy:-30,sp:[.05,-.15,.95],sw:-70,st:-.1,hf:[.12,-.42,.5],hb:[-.36,-.22,.8],lk:[.3,-.9,-.25]},1.0],
[9,{th:-25,pi:-10,ro:-22,P:[.04,-.04,.33],hy:-25,sp:[.15,-.08,.95],sw:-50,st:-.05,hf:[.3,-.35,.45],hb:[-.36,-.1,.6],lk:[.8,-.5,-.2]},.9],
[12,{th:-28,pi:-18,ro:-8,P:[0,.02,.28],hy:-10,sp:[.25,.1,.92],sw:-25,st:0,hf:[.38,.1,.4],hb:[-.32,.25,.4],lk:[1,.1,-.1]},.62],
[15,{th:0,pi:0,ro:-6,P:[-.02,.04,.41],hy:-10,sp:[.06,.12,1],sw:-25,st:0,hf:[.36,.2,.5],hb:[-.3,.22,.42],lk:[1,.35,.05]},.42]];
const SNAPN=['Approach','Compression','Lip contact','Extension + tail release','Directional spray','Recovery','Trim'];
function mixPose(a,b,t){const o={};for(const k in a)o[k]=Array.isArray(a[k])?V.mix(a[k],b[k],t):typeof a[k]==='number'?a[k]+(b[k]-a[k])*t:a[k];return o}
function snapAt(f){let i=0;while(i<SNAP.length-2&&f>=SNAP[i+1][0])i++;const A=SNAP[i],B=SNAP[i+1],u=Math.min(1,Math.max(0,(f-A[0])/(B[0]-A[0]))),t=u*u*(3-2*u);return{pose:mixPose(A[1],B[1],t),h:A[2]+(B[2]-A[2])*t,key:f===A[0]?i:f===B[0]?i+1:-1}}
function ik(a,c,l1,l2,hint){let d=V.s(c,a),L=V.l(d);const dir=V.n(d);L=Math.min(L,l1+l2-1e-3);const al=(l1*l1-l2*l2+L*L)/(2*L),hg=Math.sqrt(Math.max(0,l1*l1-al*al));let pr=V.s(hint,V.m(dir,V.d(hint,dir)));pr=V.n(pr);return[V.a(V.a(a,V.m(dir,al)),V.m(pr,hg)),V.a(a,V.m(dir,L))]}
function frame(p){const t=p.th*D,f=p.pi*D,r=p.ro*D,X=[-Math.sin(t),Math.cos(t),0],Y=[Math.cos(t),Math.sin(t),0],Z=[0,0,1];
 const X1=V.a(V.m(X,Math.cos(f)),V.m(Z,Math.sin(f))),Z1=V.a(V.m(X,-Math.sin(f)),V.m(Z,Math.cos(f)));
 return{X:X1,Y:V.a(V.m(Y,Math.cos(r)),V.m(Z1,Math.sin(r))),Z:V.a(V.m(Y,-Math.sin(r)),V.m(Z1,Math.cos(r)))}}
function skeleton(p){const hy=p.hy*D,sw=p.sw*D,hA=[Math.cos(hy),Math.sin(hy),0],P=p.P,J={};
 J.hF=V.a(P,V.m(hA,.075));J.hB=V.s(P,V.m(hA,.075));J.aF=p.fa||[.23,0,.035];J.aB=p.ba||[-.27,0,.035];
 [J.kF,J.aF]=ik(J.hF,J.aF,.245,.245,p.kf||[.35,1,.25]);[J.kB,J.aB]=ik(J.hB,J.aB,.245,.245,p.kb||[-.35,1,.25]);
 const sd=V.n(p.sp);J.sd=sd;J.N=V.a(P,V.m(sd,.3));const sA=V.n([Math.cos(sw),Math.sin(sw),p.st||0]),ch=[-Math.sin(sw),Math.cos(sw),0];
 J.sF=V.a(V.a(J.N,V.m(sA,.14)),V.m(sd,-.025));J.sB=V.a(V.s(J.N,V.m(sA,.14)),V.m(sd,-.025));
 [J.eF,J.wF]=ik(J.sF,p.hf,.16,.155,V.a(V.m(ch,-.6),[.35,0,-1]));[J.eB,J.wB]=ik(J.sB,p.hb,.16,.155,V.a(V.m(ch,-.6),[-.35,0,-1]));
 J.up=V.n(V.a(V.m(sd,.6),[0,0,.4]));J.H=V.a(J.N,V.m(J.up,.1));J.lk=V.n(p.lk);J.P=P;return J}
function canvas(w,h){return{w,h,part:new Array(w*h).fill(null),tone:new Array(w*h).fill(0),grp:new Array(w*h).fill(null)}}
function put(cv,sh,S){const m=[],x0=Math.max(0,Math.floor(sh.bb[0])),y0=Math.max(0,Math.floor(sh.bb[1])),x1=Math.min(cv.w-1,Math.ceil(sh.bb[2])),y1=Math.min(cv.h-1,Math.ceil(sh.bb[3]));
 for(let y=y0;y<=y1;y++)for(let x=x0;x<=x1;x++){const r=sh.f([x+.5,y+.5]);if(r)m.push([x,y,r])}
 const set=new Set(m.map(e=>e[1]*cv.w+e[0]));
 for(const[x,y,r]of m){const i=y*cv.w+x;let part=r.part||sh.part,t=r.tone;if(t==null){const n=r.n,nz=Math.sqrt(Math.max(0,1-n[0]*n[0]-n[1]*n[1])),d=-n[1]*CE+nz*SE;t=d>.62?0:d<.02?2:1}
  const g0=cv.grp[i];if(sh.sep&&g0&&g0!==sh.grp&&!(sh.root&&r.t<.3)&&!(cv.part[i]===part&&(g0==='torso'||sh.grp==='torso'))){const edge=!set.has(i-1)||!set.has(i+1)||!set.has(i-cv.w)||!set.has(i+cv.w);if(edge){if(S>=45)part='ink';else t=2}}
  cv.part[i]=part;cv.tone[i]=t;cv.grp[i]=sh.grp}}
function cap(a,b,ra,rb,o){const ab=V.s(b,a),l2=V.d(ab,ab)||1e-6,R=Math.max(ra,rb)+1,sl=Math.sqrt(l2);
 return Object.assign({sep:1,bb:[Math.min(a[0],b[0])-R,Math.min(a[1],b[1])-R,Math.max(a[0],b[0])+R,Math.max(a[1],b[1])+R],f:p=>{const tr=V.d(V.s(p,a),ab)/l2,t=Math.max(0,Math.min(1,tr)),q=V.a(a,V.m(ab,t)),r=Math.max(.75,ra+(rb-ra)*t),v=V.s(p,q);
  if(o.sq){if(tr<0||tr>1+.5/sl)return null;if(Math.abs(v[0]*ab[1]-v[1]*ab[0])/sl>r)return null}else if(V.l(v)>r)return null;return{n:V.m(v,1/r),t:tr}}},o)}
const GFX={stripe:(t,u)=>u<-.3&&u>-.78?'gfx':null,dip:(t,u)=>t>.38?'gfx':t>.3?'gfx2':null,slash:(t,u)=>{const k=t-u*.4;return Math.abs(k-.05)<.17?'gfx':Math.abs(k+.24)<.05?'gfx2':null}};
function boardShape(c,hv,wv,mode,look,big,fu){const det=hv[0]*wv[1]-hv[1]*wv[0],R=V.l(hv)+V.l(wv)+2;
 return{part:'deck',grp:'board',slot:'board',bb:[c[0]-R,c[1]-R,c[0]+R,c[1]+R],f:p=>{const v=V.s(p,c),t=(v[0]*wv[1]-v[1]*wv[0])/det;let u=(hv[0]*v[1]-hv[1]*v[0])/det;if(Math.abs(t)>1)return null;
  const pr=t>0?Math.pow(Math.cos(t*Math.PI/2),.62):1-.4*Math.pow(Math.max(0,(-t-.55)/.45),2);if(Math.abs(u)>pr)return null;u*=fu;
  if(mode==='shadow')return{part:'shadow',tone:0};if(mode==='rail')return{part:'deck',tone:2};
  if(mode==='bottom'){if((Math.abs(t+.78)<.07&&Math.abs(Math.abs(u)-.6)<.13)||(Math.abs(t+.88)<.06&&Math.abs(u)<.1))return{part:'ink',tone:0};return{part:'bottom',tone:Math.abs(u)<.06&&big?2:1}}
  if(t<-.5&&Math.abs(u)<.8*pr)return{part:'pad',tone:big&&(Math.abs(u)<.07||Math.abs((t*8)%1)<.2)?2:1};
  const g=GFX[look.gfx](t,u);if(g)return{part:g,tone:1};if(big&&Math.abs(u)<.05)return{part:'deck',tone:2};if(big&&Math.abs(t-.2)<.03&&Math.abs(u-.45)<.12)return{part:'gfx2',tone:1};return{part:'deck',tone:Math.abs(u)>.8*pr?0:1}}}}
function rnd(seed){let s=seed;return()=>{s=(s*1103515245+12345)&0x7fffffff;return s/0x7fffffff}}
// One rider + board sprite. S = px per body height. opt: goofy, only (slot), noFx, noShadow, parts (spray particles [[x,y,tone]] in body heights)
function sprite(p,look,S,opt){opt=opt||{};look=Object.assign({},LOOK,look);const big=S>=45,W=Math.ceil(S*2.3),H=Math.ceil(S*2.1),ox=Math.round(W/2),oy=Math.round(H*.7),cv=canvas(W,H);cv.ox=ox;cv.oy=oy;
 const F=frame(p),sg=opt.goofy?-1:1,J=skeleton(p),tw=q=>V.a(V.a(V.m(F.X,q[0]),V.m(F.Y,sg*q[1])),V.m(F.Z,q[2])),tv=q=>view(tw(q)),px=q=>{const v=tv(q);return[ox+v[0]*S,oy+v[1]*S]},dep=q=>tv(q)[2];
 const only=opt.only,list=[],r=k=>k*S;
 const C=(a,b,ra,rb,part,grp,slot,o)=>list.push(Object.assign(cap(px(a),px(b),r(ra),r(rb),Object.assign({part,grp,slot},o||{})),{z:(dep(a)+dep(b))/2+((o&&o.zb)||0)}));
 const suit=look.suit,full=suit==='full',bp=suit?'suit':'skin',bs=suit?'suit':'body';
 for(const s of['F','B']){const h=J['h'+s],k=J['k'+s],a=J['a'+s],g='leg'+s,toe=s==='F'?[.035,.07,0]:[0,.08,0];
  C(k,a,.04,.028,'skin',g,'body');if(full)C(k,V.mix(k,a,.92),.041,.03,'suit',g,'suit',{zb:-.001});
  C(V.s(a,[toe[0]*.4,toe[1]*.4,.012]),V.a(a,[toe[0],toe[1],-.012]),.026,.022,'skin',g,'body',{zb:-.002});
  C(h,k,.058,.044,'skin',g,'body',{root:1});if(suit)C(h,full?k:V.mix(h,k,.62),.059,full?.045:.05,'suit',g,'suit',{root:1,sq:!full,zb:-.001});
  if(!suit&&look.shorts){const lg=look.shorts==='long';C(h,V.mix(h,k,lg?1.1:.9),lg?.07:.07,lg?.074:.066,'shorts',g,'shorts',{root:1,sq:1,zb:-.003})}}
 C(J.hF,J.hB,.08,.08,suit?'suit':look.shorts?'shorts':'skin','torso',suit?'suit':'shorts',{zb:-.002});
 const w0=V.a(J.P,V.m(J.sd,.07)),n0=V.s(J.N,V.m(J.sd,.05));C(w0,n0,.074,.09,bp,'torso',bs);C(J.sF,J.sB,.045,.045,bp,'torso',bs,{zb:-.001});
 if(!suit&&look.shorts)C(V.a(J.hF,V.m(J.sd,.05)),V.a(J.hB,V.m(J.sd,.05)),.078,.078,'shorts','torso','shorts',{zb:-.004,band:1});
 // short shorts only: a waist raised above the hips with a waistband, drawn straight after the torso (over its skin,
 // under anything nearer the camera). Seen from behind and above, the torso otherwise hides the whole waist.
 if(!suit&&look.shorts==='short'){const zT=(dep(w0)+dep(n0))/2,at=(a,b,z)=>({zb:z-(dep(a)+dep(b))/2}),
  bA=V.a(J.hF,V.m(J.sd,.08)),bB=V.a(J.hB,V.m(J.sd,.08)),wA=V.a(J.hF,V.m(J.sd,.05)),wB=V.a(J.hB,V.m(J.sd,.05));
  C(bA,bB,.079,.079,'shorts','torso','shorts',Object.assign(at(bA,bB,zT-.0004),{band:1}));C(wA,wB,.08,.08,'shorts','torso','shorts',at(wA,wB,zT-.0006))}
 for(const s of['F','B']){const sh=J['s'+s],e=J['e'+s],w=J['w'+s],g='arm'+s,hd=V.a(w,V.m(V.n(V.s(w,e)),.03));
  C(sh,e,.038,.03,'skin',g,'body',{root:1});C(e,w,.03,.023,'skin',g,'body',{zb:-.001});C(w,hd,.027,.025,'skin',g,'body',{zb:-.002});
  if(suit){C(sh,e,.04,.032,'panel',g,'suit',{root:1,zb:-.003});if(full)C(e,V.mix(e,w,.95),.031,.025,'suit',g,'suit',{zb:-.004})}}
 C(J.N,J.H,.03,.03,'skin','head','body',{root:1});
 // head: sphere, face where the surface faces the look direction
 const hc=px(J.H),hr=r(.068),rx=hr*.92,ry=hr*1.06,lv=tv(J.lk),uv=tv(J.up),hs=look.hood?'crop':look.hair,hx=hs==='crop'?1.08:hs==='mop'?1.3:1.16,bk=V.n([-J.lk[0],-J.lk[1],0]);
 if(hs==='mop')C(V.a(J.H,V.m(bk,.03)),V.a(V.a(J.H,V.m(bk,.07)),V.m(J.up,-.075)),.05,.034,'hair','head','hair',{zb:.002});
 if(hs==='long')C(V.a(J.H,V.m(bk,.035)),V.a(V.s(J.N,V.m(J.sd,.13)),V.m(bk,.075)),.062,.04,'hair','head','hair',{zb:.002});
 const headAt=(slot)=>({part:'hair',grp:'head',slot,sep:1,z:dep(J.H)-.01-(slot==='hair'?.001:0),bb:[hc[0]-rx*hx-1,hc[1]-ry*hx-1,hc[0]+rx*hx+1,hc[1]+ry*hx+1],f:q=>{const e=[(q[0]-hc[0])/rx,(q[1]-hc[1])/ry],d2=e[0]*e[0]+e[1]*e[1];
  if(d2<=1){const n3=[e[0],e[1],-Math.sqrt(1-d2)],fc=V.d(n3,lv),tp=V.d(n3,uv);if(fc>.28&&!(tp>.5&&fc<.85))return slot==='hair'?null:{part:'skin',n:e,t:1};return slot==='hair'?{part:'hair',n:e,t:1}:{part:'skin',n:e,t:1}}
  if(slot==='hair'&&d2<=hx*hx){const n3=[e[0]/hx,e[1]/hx,0];if(V.d(n3,lv)>.55||V.d(n3,uv)<-.6&&hs==='crop')return null;return{part:'hair',n:[e[0]/hx,e[1]/hx],t:1}}return null}});
 list.push(headAt('body'));list.push(headAt('hair'));
 // ride cosmetics (art/sprites/overlays): only drawn when the look asks for them, so the base sheets don't change.
 // Parts 'acc'/'acc2' are coloured by the item; the overlay builder diffs these renders against the base variant.
 if(look.top){const big2=look.top==='impact'?.006:0;
  C(w0,n0,.077+big2,.093+big2,'acc','torso','acc',{zb:-.0025});C(J.sF,J.sB,.048+big2,.048+big2,'acc','torso','acc',{zb:-.0027});
  if(look.top==='rash')for(const s of['F','B'])C(J['s'+s],V.mix(J['s'+s],J['e'+s],.55),.041,.034,'acc','arm'+s,'acc',{root:1,zb:-.0035});
  if(look.top==='impact'){const m1=V.mix(w0,n0,.45),m2=V.mix(w0,n0,.62);C(m1,m2,.078+big2,.08+big2,'acc2','torso','acc',{zb:-.003})}}
 if(look.booties){const up=look.booties==='high'?.45:look.booties==='split'?.7:.78;for(const s of['F','B']){const k=J['k'+s],a=J['a'+s],g='leg'+s,toe=s==='F'?[.035,.07,0]:[0,.08,0];
  C(V.mix(k,a,up),a,.034,.031,'acc',g,'acc',{zb:-.006});C(V.s(a,[toe[0]*.4,toe[1]*.4,.012]),V.a(a,[toe[0],toe[1],-.012]),.029,.025,'acc',g,'acc',{zb:-.007});
  if(look.booties==='split')C(V.a(a,[toe[0]*.55,toe[1]*.55,-.012]),V.a(a,[toe[0]*.95,toe[1]*.95,-.012]),.006,.006,'ink',g,'acc',{zb:-.008})}}
 if(look.wrist){const e=J.eB,w=J.wB;C(V.mix(e,w,.74),V.mix(e,w,.9),.03,.027,look.wrist==='watch'?'acc':'acc','armB','acc',{zb:-.0045});
  if(look.wrist==='watch')C(V.mix(e,w,.8),V.mix(e,w,.84),.012,.012,'acc2','armB','acc',{zb:-.0046})}
 if(look.neck){const sw2=p.sw*D,ch2=[-Math.sin(sw2),Math.cos(sw2),0],nb=V.s(J.N,V.m(J.sd,.02));
  C(V.a(nb,V.m(ch2,.035)),V.s(nb,V.m(ch2,.035)),.012,.012,look.neck==='chain'?'acc':'acc2','torso','acc',{zb:-.005});
  if(look.neck!=='cord'&&look.neck!=='chain'||look.neck==='pendant')C(V.a(V.s(J.N,V.m(J.sd,.06)),V.m(ch2,.045)),V.a(V.s(J.N,V.m(J.sd,.075)),V.m(ch2,.045)),.014,.012,'acc','torso','acc',{zb:-.006})}
 if(look.hood){const hx2=1.2;list.push({part:'acc',grp:'head',slot:'acc',sep:1,z:dep(J.H)-.013,bb:[hc[0]-rx*hx2-1,hc[1]-ry*hx2-1,hc[0]+rx*hx2+1,hc[1]+ry*hx2+1],f:q=>{const e=[(q[0]-hc[0])/rx,(q[1]-hc[1])/ry],d2=e[0]*e[0]+e[1]*e[1];
   if(d2<=1){const n3=[e[0],e[1],-Math.sqrt(1-d2)],fc=V.d(n3,lv),tp=V.d(n3,uv);if(fc>.5&&tp<.55)return null;return{part:'acc',n:e}}
   if(d2<=hx2*hx2)return{part:'acc',n:[e[0]/hx2,e[1]/hx2]};return null}});
  C(J.N,V.mix(J.N,J.H,.6),.05,.05,'acc','head','acc',{zb:-.012})}
 list.sort((a,b)=>b.z-a.z);
 // board
 const FB=p.board?frame(p.board):F,c=p.board?px(p.board.at):[ox,oy],hv=V.m(view(FB.X),.52*S).slice(0,2),wv=V.m(view(FB.Y),.135*S).slice(0,2),toCam=[Math.sin(AZ)*CE,-Math.cos(AZ)*CE,SE],deckUp=V.d(FB.Z,toCam)>0,th=V.m(view(FB.Z),-(deckUp?1:-1)*Math.max(1,S*.03)).slice(0,2),fu=opt.goofy?-1:1,bOK=(!only||only==='board')&&(!p.show||p.show.includes('board'));
 if(!opt.noShadow&&!only)put(cv,boardShape(V.a(c,[S*.03,S*(.06+(p.lift||0)*.8)]),hv,V.m(wv,1.15),'shadow',look,big,1),S);
 const drawBoard=()=>{if(!bOK)return;put(cv,boardShape(V.a(c,th),hv,wv,'rail',look,big,fu),S);put(cv,boardShape(c,hv,wv,deckUp?'deck':'bottom',look,big,fu),S)};
 if(deckUp)drawBoard();
 for(const sh of list){if(only&&sh.slot!==only)continue;if(p.show&&!p.show.includes(sh.grp))continue;const f0=sh.f;if(sh.band)sh.f=q=>{const v=f0(q);return v&&{tone:2,t:v.t,n:v.n}};put(cv,sh,S)}
 if(!deckUp)drawBoard();
 const tail=V.s(c,V.m(hv,.95)),nh=V.n(hv),wd=V.n(wv),pts=[],dab=(q,z,t)=>{for(let dy=0;dy<z;dy++)for(let dx=0;dx<z;dx++)pts.push([Math.round(q[0])+dx,Math.round(q[1])+dy,t])};
 if(!opt.noFx&&!only){const R=rnd(7+Math.round(p.th)),z2=S>=45?2:1;
  if(p.fx==='trail')for(let i=0;i<S*.6;i++){const k=i/(S*.6);if(R()<k*.6)continue;dab(V.a(V.a(tail,V.m(nh,-k*S*.6)),V.m(wd,(R()-.5)*V.l(wv)*(1+k*3))),k<.4?z2+1:z2,k>.5?1:0)}
  if(p.fx==='fan')for(let i=0;i<S*1.4;i++){const a=-2.9+R()*1.5,d=(.1+Math.pow(R(),1.3)*.6)*S;dab(V.a(tail,[Math.cos(a)*d,Math.sin(a)*d]),d<S*.3?z2+1:z2,d>S*.4?1:0)}
  for(const q of opt.parts||[])dab([ox+q[0]*S,oy+q[1]*S],q[3]>.5?z2+1:z2,q[2])}
 for(const[x,y,t]of pts){if(x<0||y<0||x>=W||y>=H)continue;const k=y*W+x;if(cv.part[k]&&cv.part[k]!=='shadow')continue;cv.part[k]='fx';cv.tone[k]=t}
 if(look.leash&&!only){const a0=px(J.aB),n=40,th2=look.leash==='thick'?2:1;for(let i=0;i<=n;i++){const t=i/n,q=V.a(V.mix(a0,tail,t),[0,Math.sin(t*Math.PI)*S*.05]);
   for(let d=0;d<th2;d++){const x=Math.round(q[0])+d,y=Math.round(q[1]);if(x<0||y<0||x>=W||y>=H)continue;const k=y*W+x;if(cv.part[k]&&cv.part[k]!=='deck'&&cv.part[k]!=='bottom'&&cv.part[k]!=='pad'&&cv.part[k]!=='shadow')continue;
    cv.part[k]=look.leash==='coil'&&(i>>1)%2?'acc2':'acc';cv.tone[k]=1}}}
 if(look.padPat&&!only){const tl=tail;for(let i=0;i<W*H;i++){if(cv.part[i]!=='pad')continue;const x=i%W,y=(i/W)|0,d=Math.hypot(x-tl[0],y-tl[1]);
   if(look.padPat==='arch'&&d<S*.07)cv.part[i]='acc';else if(look.padPat==='grid'&&(x+y)%3===0)cv.part[i]='acc';else if(look.padPat==='lava'&&(x*3+y*5)%4===0)cv.part[i]=(x+y)%2?'acc':'acc2'}}
 // optional: hide everything below a screen line (p.clip, body heights below the pivot). p.show skips groups above.
 if(p.clip!=null)for(let i=oy*W+Math.ceil(p.clip*S)*W;i<W*H;i++)if(i>=0){cv.part[i]=null;cv.tone[i]=0}
 // full dark outline
 const solid=i=>cv.part[i]&&cv.part[i]!=='fx'&&cv.part[i]!=='shadow',ad=[];for(let y=0;y<H;y++)for(let x=0;x<W;x++){const i=y*W+x;if(solid(i))continue;if((x>0&&solid(i-1))||(x<W-1&&solid(i+1))||(y>0&&solid(i-W))||(y<H-1&&solid(i+W)))ad.push(i)}for(const i of ad){cv.part[i]='ink';cv.tone[i]=0}
 cv.tail=[(tail[0]-ox)/S,(tail[1]-oy)/S];cv.look=look;return cv}
function mirror(cv){const o=canvas(cv.w,cv.h);for(let y=0;y<cv.h;y++)for(let x=0;x<cv.w;x++){const a=y*cv.w+x,b=y*cv.w+(cv.w-1-x);o.part[b]=cv.part[a];o.tone[b]=cv.tone[a]}o.ox=cv.w-1-cv.ox;o.oy=cv.oy;o.look=cv.look;return o}
// snap animation frames with a simple spray particle system (rider-relative, body heights)
function snapFrames(n){const out=[],ps=[],R=rnd(5);let prev=null;
 for(let f=0;f<n;f++){const k=snapAt(f),cv0=sprite(k.pose,{},40,{noFx:1,noShadow:1,goofy:1}),tail=cv0.tail;
  if(prev&&f>=5&&f<=10){const vx=tail[0]-prev[0],vy=tail[1]-prev[1],sp=Math.hypot(vx,vy),m=f>=6&&f<=9?26:8;for(let i=0;i<m;i++){const a=Math.atan2(vy,vx)+(R()-.5)*1.3,s=sp*(.5+R()*1.1)+.04;ps.push({x:tail[0]+(R()-.5)*.08,y:tail[1]+(R()-.5)*.08,vx:Math.cos(a)*s,vy:Math.sin(a)*s-.07,age:0,big:R()})}}
  for(const q of ps){q.x+=q.vx;q.y+=q.vy;q.vy+=.022;q.vx*=.86;q.y+=.012;q.age++}
  out.push({f,pose:k.pose,h:k.h,key:k.key,parts:ps.filter(q=>q.age<7).map(q=>[q.x,q.y,q.age>3?1:0,q.age<3?q.big:0])});prev=tail}return out}
// ---------- Newport scene, build camera with framing config ----------
const SEC=[[0,40,30,.9,'open_wall'],[40,34,60,1.1,'bowl'],[74,34,94,1.0,'ramp'],[108,34,128,.76,'crumble'],[142,34,162,1.1,'bowl'],[176,40,196,.95,'closeout']];
const sm=x=>{const t=Math.min(1,Math.max(0,x));return t*t*(3-2*t)},lp=(a,b,t)=>a+(b-a)*t;
function lipFrac(s,foam){let i=0;while(i<SEC.length-1&&s>=SEC[i][0]+SEC[i][1])i++;const c=SEC[i];let f=c[3];const toEnd=c[0]+c[1]-s,toStart=s-c[0];
 if(toEnd<4&&i<SEC.length-1)f=lp(SEC[i+1][3],f,sm(.5+toEnd/8));if(toStart<4&&i>0)f=lp(SEC[i-1][3],f,sm(.5+toStart/8));const d=s-c[2];
 if(c[4]==='bowl')f+=.2*Math.exp(-(d*d)/30);else if(c[4]==='ramp'){if(d>-8&&d<=0)f+=.34*sm((d+8)/8);else if(d>0&&d<1.6)f+=.34*(1-d/1.6)}else if(c[4]==='crumble')f-=.12*Math.exp(-(d*d)/60);
 if(s<0)f*=sm(1+s/6);if(s<foam)f=lp(f,.42+.05*Math.sin(s*1.7),sm((foam-s)/2.5));return f}
const SCN={W:195,H:422,sky:['#2B1055','#4A1A6B','#7B2B7F','#B8407A','#E8615F','#F79A4B','#FCD265'],bands:['#1B6470','#BFF3E0','#63D6C0','#2BB3A6','#1B8C93','#17687F','#164A6B'],sea:'#1C6A78',foam:'#F4FFF9',puff:'#BFE6DC'};
const CAM={current:{dist:20,focal:324,yaw:.2,cx:.56,hor:.26,fx:.5,kx:.62,ky:8.8,fy:.55},
medium:{dist:7.28,focal:300,yaw:.26,cx:.6,hor:.2,fx:.72,kx:.42,ky:3.98,fy:.75},
close:{dist:5.68,focal:330,yaw:.3,cx:.62,hor:.17,fx:.8,kx:.373,ky:3.29,fy:.8}};
function camera(v,cf){const fW=216,fH=384,sc=Math.max(390/fW,844/fH),offX=(390-fW*sc)/2,k=sc/2,faceW=7*.85,faceH=3.5,hor=fH*cf.hor;
 const wp=(s,hq)=>[(.5-hq)*faceW,hq>0?Math.pow(Math.min(hq,1.1),1.8)*faceH*lipFrac(s,v.foam):0];
 const sa=wp(v.s,v.h),camX=sa[0]*cf.fx+faceW*cf.kx,camY=sa[1]*cf.fy+cf.ky,camS=v.s-cf.dist,focal=cf.focal,cx=fW*cf.cx;
 const proj=(s,x,y)=>{const dx=x-camX,dz0=s-camS,xr=dx*Math.cos(cf.yaw)+dz0*Math.sin(cf.yaw),dz=Math.max(.7,-dx*Math.sin(cf.yaw)+dz0*Math.cos(cf.yaw));return{p:[(offX+(cx+xr*focal/dz)*sc)/2,((hor+(camY-y)*focal/dz)*sc)/2],u:focal/dz*k}};
 return{on:(s,hq,lift)=>{const w=wp(s,hq);return proj(s,w[0],w[1]+(lift||0))},camS,horY:hor*k}}
function scene(v,cf,mir){const C=camera(v,cf),W=SCN.W,H=SCN.H,g=new Array(W*H).fill(null),E=[-3.2,0,.18,.36,.54,.72,.88,1];
 const hy=Math.round(C.horY);for(let y=0;y<H;y++)for(let x=0;x<W;x++)g[y*W+x]=y<hy?'sky'+Math.min(6,Math.floor(y/hy*7)):'sea';
 const quad=(pts,code)=>{const xs=pts.map(p=>p[0]),ys=pts.map(p=>p[1]),x0=Math.max(0,Math.floor(Math.min(...xs))),x1=Math.min(W-1,Math.ceil(Math.max(...xs))),y0=Math.max(0,Math.floor(Math.min(...ys))),y1=Math.min(H-1,Math.ceil(Math.max(...ys)));
  for(let y=y0;y<=y1;y++)for(let x=x0;x<=x1;x++){const p=[x+.5,y+.5];let ins=false;for(let i=0,j=pts.length-1;i<pts.length;j=i++){const a=pts[i],b=pts[j];if((a[1]>p[1])!==(b[1]>p[1])&&p[0]<(b[0]-a[0])*(p[1]-a[1])/(b[1]-a[1])+a[0])ins=!ins}if(ins)g[y*W+x]=code}};
 const line=(a,c,code,th,dith)=>{const n=Math.ceil(Math.max(Math.abs(c[0]-a[0]),Math.abs(c[1]-a[1])))||1;for(let t=0;t<=n;t++){const x=Math.round(a[0]+(c[0]-a[0])*t/n),y=Math.round(a[1]+(c[1]-a[1])*t/n);for(let d=0;d<th;d++){const X=x+d;if(X>=0&&y>=0&&X<W&&y<H&&(!dith||(x+y)%2===0))g[y*W+X]=code}}};
 const sl=[];let dz=1.2;while(dz<150){sl.push(C.camS+dz);dz*=1.1}
 const rows=sl.map(s=>E.map(e=>C.on(s,e).p));
 for(let i=rows.length-2;i>=0;i--)for(let b=0;b<7;b++)quad([rows[i][b],rows[i][b+1],rows[i+1][b+1],rows[i+1][b]],'band'+b);
 for(let m=Math.ceil(C.camS/3)*3+3;m<C.camS+60;m+=3)for(let b=1;b<7;b++)line(C.on(m,E[b]).p,C.on(m,E[b+1]).p,'line',1,1);
 const wh=sl.filter(s=>s<v.foam).concat([v.foam]);for(let i=0;i<wh.length-1;i++)for(let j=0;j<8;j++)quad([C.on(wh[i],j/8).p,C.on(wh[i],(j+1)/8).p,C.on(wh[i+1],(j+1)/8).p,C.on(wh[i+1],j/8).p],'foam');
 const R=rnd(11);for(let i=0;i<W*H;i++)if(g[i]==='foam'){const x=i%W;if(R()<.02&&g[i+1]==='foam'&&x%2===0)g[i]=g[i+1]='puff'}
 for(let i=0;i<=6;i++){const q=C.on(v.foam,i/6,.3*Math.sin(i*1.7)),rr=Math.min(q.u*.6,26);for(let y=Math.floor(q.p[1]-rr);y<=q.p[1]+rr;y++)for(let x=Math.floor(q.p[0]-rr);x<=q.p[0]+rr;x++){if(x<0||y<0||x>=W||y>=H)continue;const d=Math.hypot(x+.5-q.p[0],y+.5-q.p[1]);if(d<=rr)g[y*W+x]=d>rr*.6&&(y+.5>q.p[1])?'puff':'foam'}}
 for(let i=0;i<rows.length-1;i++)line(rows[i][7],rows[i+1][7],'foam',2,0);
 const rp=C.on(v.s,v.h,v.lift||0);let rider=rp.p;
 if(mir){for(let y=0;y<H;y++)for(let x=0;x<W/2;x++){const a=y*W+x,b=y*W+(W-1-x),t=g[a];g[a]=g[b];g[b]=t}rider=[W-rider[0],rider[1]]}
 return{w:W,h:H,g,rider,u:rp.u}}
const sceneColor=c=>c.startsWith('sky')?SCN.sky[+c[3]]:c.startsWith('band')?SCN.bands[+c[4]]:c==='sea'?SCN.sea:c==='foam'?SCN.foam:c==='puff'?SCN.puff:c==='line'?'#A9EAD6':'#000000';
function rects(w,h,get){const out={},used=new Uint8Array(w*h);
 for(let y=0;y<h;y++)for(let x=0;x<w;x++){const i=y*w+x,c=get(i);if(!c||used[i])continue;let x2=x;while(x2+1<w&&get(y*w+x2+1)===c&&!used[y*w+x2+1])x2++;let y2=y;o:while(y2+1<h){for(let k=x;k<=x2;k++)if(get((y2+1)*w+k)!==c||used[(y2+1)*w+k])break o;y2++}
  for(let yy=y;yy<=y2;yy++)for(let xx=x;xx<=x2;xx++)used[yy*w+xx]=1;(out[c]=out[c]||[]).push([x,y,x2-x+1,y2-y+1])}return out}
const code=cv=>i=>cv.part[i]?cv.part[i]+':'+cv.tone[i]:null;
return{RAMP,LOOK,LAYER,POSES,SNAP,SNAPN,CAM,SCN,color,sprite,mirror,snapAt,snapFrames,scene,camera,sceneColor,rects,code,skeleton,mixPose}})();
export default G2;
export const {RAMP,LOOK,LAYER,POSES,SNAP,SNAPN,CAM,SCN,color,sprite,mirror,snapAt,snapFrames,scene,camera,sceneColor,rects,code,skeleton,mixPose}=G2;