// The logo: a horned skull with fel-green eye fire and a soul shard, in a 400x400 box. f = flicker 0..1
const skull=(()=>{
const INK='#120820', n1=v=>v.toFixed(1);
// symmetric closed shape from its right half: start point, then [c1x,c1y,c2x,c2y,x,y] segments going down to the middle
function sym(s,segs){let d=`M${s[0]} ${s[1]}`,p=s,ps=[s];for(const g of segs){d+=` C${g.join(' ')}`;p=[g[4],g[5]];ps.push(p)}
 for(let i=segs.length-1;i>=0;i--){const g=segs[i],q=ps[i];d+=` C${400-g[2]} ${g[3]} ${400-g[0]} ${g[1]} ${400-q[0]} ${q[1]}`}return d+' Z'}
const mir=s=>`<g>${s}</g><g transform="translate(400 0) scale(-1 1)">${s}</g>`;
// a tapered, ridged horn along a centre line fn(t)->[x,y]; w(t) half width
function horn(fn,w,ridges,o={}){const N=60,A=[],B=[],at=t=>{const e=.002,a=fn(Math.max(0,t-e)),b=fn(Math.min(1,t+e)),dx=b[0]-a[0],dy=b[1]-a[1],l=Math.hypot(dx,dy),p=fn(t),r=w(t);return{p,nx:-dy/l,ny:dx/l,tx:dx/l,ty:dy/l,r}};
 for(let i=0;i<=N;i++){const q=at(i/N);A.push([q.p[0]+q.nx*q.r,q.p[1]+q.ny*q.r]);B.push([q.p[0]-q.nx*q.r,q.p[1]-q.ny*q.r])}
 const poly=(a,b)=>'M'+a.concat(b.slice().reverse()).map(p=>n1(p[0])+' '+n1(p[1])).join(' L')+' Z',mid=A.map((p,i)=>[(p[0]*.42+B[i][0]*.58),(p[1]*.42+B[i][1]*.58)]);
 let r='';for(let i=1;i<=ridges;i++){const t=Math.pow(i/(ridges+1),.92),q=at(t),k=q.r;r+=`<path d="M${n1(q.p[0]+q.nx*k)} ${n1(q.p[1]+q.ny*k)} Q${n1(q.p[0]+q.tx*k*.55)} ${n1(q.p[1]+q.ty*k*.55)} ${n1(q.p[0]-q.nx*k)} ${n1(q.p[1]-q.ny*k)}" fill="none" stroke="${INK}" stroke-width="${n1(2.5+k*.1)}" stroke-linecap="round"/>`}
 const side=o.flip?poly(mid,B):poly(A,mid);
 return`<path d="${poly(A,B)}" fill="${o.fill||'url(#hrn)'}" stroke="${INK}" stroke-width="9" stroke-linejoin="round"/><path d="${side}" fill="#120820" opacity=".34"/>${r}<path d="${poly(A,B)}" fill="none" stroke="${INK}" stroke-width="9" stroke-linejoin="round"/>`}
const bez=(a,b,c,d)=>t=>{const u=1-t;return[0,1].map(i=>u*u*u*a[i]+3*u*u*t*b[i]+3*u*t*t*c[i]+t*t*t*d[i])};
const ram=t=>{const a=(-150+t*-395)*-1*Math.PI/180,r=72*(1-t*.62);return[318+Math.cos(a)*r*1.05,152+Math.sin(a)*r]};
const HORNS={
 ram:()=>mir(horn(ram,t=>31*Math.pow(1-t,.75)+1.5,9)),
 tall:()=>mir(horn(bez([238,150],[372,150],[394,60],[322,2]),t=>30*Math.pow(1-t,.72)+1,7,{flip:1})),
 bull:()=>mir(horn(bez([262,138],[340,150],[398,118],[388,26]),t=>29*Math.pow(1-t,.7)+1,6,{flip:1}))};
const SK=sym([200,96],[[254,94,300,118,306,166],[308,184,300,196,308,214],[316,236,302,256,272,264],[266,267,264,274,262,286],[244,300,222,304,200,304]]);
const JAW=sym([200,290],[[230,290,254,286,268,268],[274,286,272,312,262,328],[250,346,240,356,232,366],[222,372,212,366,200,366]]);
// one row of teeth: x edges fan out from the middle, the row bends up towards the cheeks
function row(y0,y1,k,up){const e=[0,18,34.5,48.5,59].map(v=>v*k),c=x=>-x*x*.0042;let o='';for(let i=3;i>=0;i--){const a=e[i],b=e[i+1],w=b-a,r=w*.34,A=y0+c(a),B=y0+c(b),C=y1+c(a),D=y1+c(b),m=(a+b)/2,X=v=>n1(200+v);
 const d=up?`M${X(a)} ${n1(A+5)} Q${X(m)} ${n1(Math.min(A,B)-5)} ${X(b)} ${n1(B+5)} L${X(b-.6)} ${n1(D-r)} Q${X(b-.8)} ${n1(D)} ${X(b-r)} ${n1(D)} L${X(a+r)} ${n1(C)} Q${X(a+.4)} ${n1(C)} ${X(a)} ${n1(C-r)} Z`
 :`M${X(a)} ${n1(A+r)} Q${X(a+.4)} ${n1(A)} ${X(a+r)} ${n1(A)} L${X(b-r)} ${n1(B)} Q${X(b-.6)} ${n1(B)} ${X(b)} ${n1(B+r)} L${X(b)} ${n1(D-5)} Q${X(m)} ${n1(Math.max(C,D)+5)} ${X(a)} ${n1(C-5)} Z`;
 o+=`<path d="${d}" fill="${up?'url(#tu)':'url(#tl)'}" stroke="${INK}" stroke-width="4.5" stroke-linejoin="round"/>`}return mir(o)}
const SOCK='M213 226 L292 184 C306 204 302 236 276 250 C250 260 220 250 213 226 Z';
const EYE='M224 230 L286 197 C290 216 276 236 254 240 C240 241 229 238 224 230 Z', EY2='M238 228 L276 208 C276 220 266 230 254 232 C247 233 241 232 238 228 Z';
const EF='M270 232 C296 220 296 196 292 184 C304 176 306 160 302 142 C318 158 320 172 316 184 C326 180 330 168 330 158 C342 190 322 236 270 232 Z';
const FT=sym([200,-28],[[206,6,236,22,238,56],[250,44,254,20,250,0],[276,22,288,50,286,84],[300,76,308,58,308,40],[330,70,334,104,322,136],[334,132,344,120,348,104],[362,150,346,220,300,262],[270,280,230,290,200,290]]);
const FT2=sym([200,30],[[206,50,226,62,226,92],[240,82,246,66,246,50],[264,70,270,94,266,116],[284,112,292,100,294,88],[312,130,312,180,290,230],[260,250,230,260,200,260]]);
function SKULL(o){const col=o.col||'#6dff45',lt=o.lt||'#efffd6';return`<defs>
<linearGradient id="hrn" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${o.h1||'#d8c8ee'}"/><stop offset=".5" stop-color="${o.h2||'#8a6db4'}"/><stop offset="1" stop-color="${o.h3||'#4a3170'}"/></linearGradient>
<linearGradient id="bn" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fffaf0"/><stop offset=".5" stop-color="#e2d6cc"/><stop offset="1" stop-color="#a08fa6"/></linearGradient>
<linearGradient id="jw" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8f7d98"/><stop offset="1" stop-color="#cbbcc6"/></linearGradient>
<linearGradient id="fg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${lt}"/><stop offset=".5" stop-color="${col}"/><stop offset="1" stop-color="#138a3e"/></linearGradient>
<linearGradient id="tu" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#d9c8b8"/><stop offset=".4" stop-color="#fff8ea"/><stop offset="1" stop-color="#fff8ea"/></linearGradient><linearGradient id="tl" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#e6dad6"/><stop offset="1" stop-color="#b3a2b2"/></linearGradient><linearGradient id="fg2" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#7dff55"/><stop offset=".6" stop-color="#1fae45"/><stop offset="1" stop-color="#0c6a34"/></linearGradient><clipPath id="ck"><path d="${SK}"/></clipPath><clipPath id="cj"><path d="${JAW}"/></clipPath>
<filter id="s8" x="-60%" y="-60%" width="220%" height="220%"><feGaussianBlur stdDeviation="9"/></filter><filter id="s26" x="-60%" y="-60%" width="220%" height="220%"><feGaussianBlur stdDeviation="26"/></filter></defs>
<ellipse cx="200" cy="230" rx="140" ry="120" fill="${col}" opacity="${(.26+.24*(o.f??.5)).toFixed(3)}" filter="url(#s26)"/>
${o.fire?`<g transform="translate(0 6)"><path d="${FT}" fill="${col}" opacity=".6" filter="url(#s26)"/><path d="${FT}" fill="url(#fg2)" stroke="${INK}" stroke-width="9" stroke-linejoin="round"/><path d="${FT2}" fill="url(#fg)"/></g>`:''}
${HORNS[o.horns]()}
${o.nojaw?'':`<path d="${JAW}" fill="url(#jw)" stroke="${INK}" stroke-width="9" stroke-linejoin="round"/><g clip-path="url(#cj)"><path d="M200 290 L290 260 L290 380 L200 380 Z" fill="${INK}" opacity=".2"/><path d="M128 268 L272 268 L262 306 Q246 334 200 338 Q154 334 138 306 Z" fill="${INK}"/><path d="M200 350 L200 360" stroke="${INK}" stroke-width="4" stroke-linecap="round" opacity=".6"/></g>${row(317,337,.9,0)}`}
<path d="${SK}" fill="url(#bn)" stroke="${INK}" stroke-width="9" stroke-linejoin="round"/>
<g clip-path="url(#ck)"><path d="M214 60 C250 110 262 150 252 190 L300 260 L250 310 L330 310 L330 60 Z" fill="#5a3a86" opacity=".26"/>
<path d="M92 186 C100 218 108 236 140 262 L146 310 L90 310 Z" fill="#5a3a86" opacity=".18"/><path d="M116 158 C122 130 146 114 174 110 C150 122 136 138 130 160 Z" fill="#fff" opacity=".9"/>
${mir('<path d="M302 236 C284 250 262 254 248 262 C250 276 254 286 262 296 L300 290 Z" fill="#3a2160" opacity=".45"/>')}</g>
${mir(`<path d="${SOCK}" fill="${INK}"/>`)}
${mir(`<path d="${SOCK}" fill="${col}" opacity=".4" filter="url(#s8)"/><path d="${EYE}" fill="${col}" filter="url(#s8)"/><path d="${EYE}" fill="url(#fg)"/><path d="${EY2}" fill="#fbfff0"/>`)}
${o.trail?mir(`<g transform="translate(290 236) skewX(${n1(((o.f??.5)-.5)*-9)}) scale(1 ${(.9+.2*(o.f??.5)).toFixed(3)}) translate(-290 -236)"><path d="${EF}" fill="${col}" opacity=".8" filter="url(#s8)"/><path d="${EF}" fill="url(#fg)" stroke="${INK}" stroke-width="5" stroke-linejoin="round"/></g><path d="${EYE}" fill="url(#fg)"/><path d="${EY2}" fill="#fbfff0"/>`):''}
${mir(`<path d="M200 214 C222 212 250 184 302 166 L296 186 L214 230 C210 228 204 224 200 226 Z" fill="#fff6ea"/><path d="M200 224 C206 222 210 226 213 230 L296 186" fill="none" stroke="${INK}" stroke-width="7" stroke-linejoin="round" stroke-linecap="round"/><path d="M212 204 C234 194 254 176 290 164" fill="none" stroke="${INK}" stroke-width="4" stroke-linecap="round" opacity=".75"/>`)}
<path d="M193 190 L197 206 M207 190 L203 206" stroke="${INK}" stroke-width="4" stroke-linecap="round" opacity=".75"/>
<path d="M200 242 C208 248 222 266 216 276 C210 280 204 274 200 268 C196 274 190 280 184 276 C178 266 192 248 200 242 Z" fill="${INK}"/>
${o.nojaw?row(292,326,1,1):row(291,315,1,1)}
<path d="M256 104 L246 122 L258 134 L250 150 M258 134 L272 138" fill="none" stroke="${INK}" stroke-width="5" stroke-linejoin="round" stroke-linecap="round"/>
${o.gem?`<path d="M200 108 L217 134 L200 178 L183 134 Z" fill="#b05cff" filter="url(#s8)"/><path d="M200 108 L217 134 L200 178 L183 134 Z" fill="#a45cf5" stroke="${INK}" stroke-width="6" stroke-linejoin="round"/><path d="M200 114 L202 138 L187 134 Z" fill="#f0e0ff"/><path d="M202 138 L213 135 L200 170 Z" fill="#6a30c0"/>`:''}`}

return f=>`<g transform="translate(200 200) scale(.96) translate(-200 -178)">${SKULL({horns:'bull',gem:1,trail:1,nojaw:1,f})}</g>`})();
