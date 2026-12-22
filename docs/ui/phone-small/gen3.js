const {chromium}=require('playwright');const fs=require('fs');
const bg='data:image/jpeg;base64,'+fs.readFileSync('bg.jpg').toString('base64');
const CX=748,CY=326,RI=52,RO=152,A0=203,A1=68,N=5; // dial centre, radii, arc (deg, counter-clockwise from right)
const P='#ECE5D3',B='#CFA24A',L='#15171A',R='#97302B',BL='#2B4476';
const pt=(r,a)=>[CX+r*Math.cos(a*Math.PI/180),CY-r*Math.sin(a*Math.PI/180)];
const sector=(a,b,ri,ro)=>{const[x1,y1]=pt(ro,a),[x2,y2]=pt(ro,b),[x3,y3]=pt(ri,b),[x4,y4]=pt(ri,a);return `M${x1} ${y1}A${ro} ${ro} 0 0 1 ${x2} ${y2}L${x3} ${y3}A${ri} ${ri} 0 0 0 ${x4} ${y4}Z`};
const arc=(r,a,b)=>{const[x1,y1]=pt(r,a),[x2,y2]=pt(r,b);return `M${x1} ${y1}A${r} ${r} 0 ${Math.abs(a-b)>180?1:0} 1 ${x2} ${y2}`};
const s=`fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"`;
const I={ // 32x32 icons centred on 0,0
 Position:`<path ${s} d="M-12 9h5M-2.5 9h5M7 9h5M0 3v-14M-5-6l5-5 5 5"/>`,
 Follow:`<path ${s} d="M-9-8l8 8-8 8M2-8l8 8-8 8"/>`,
 Halt:`<path ${s} d="M-7 2v-6a2 2 0 0 1 4 0v-4a2 2 0 0 1 4 0v1a2 2 0 0 1 4 0v3a2 2 0 0 1 4 0v7c0 5-3 9-7 9s-6-2-8-6l-4-6a2 2 0 0 1 3-2z"/>`,
 Line:`<g fill="currentColor">${[-10,-5,0,5,10].map(x=>`<circle cx="${x}" cy="-3" r="1.9"/><circle cx="${x}" cy="3.5" r="1.9"/>`).join('')}</g>`,
 Column:`<g fill="currentColor">${[-9,-4.5,0,4.5,9].map(y=>`<circle cx="-3" cy="${y}" r="1.9"/><circle cx="3" cy="${y}" r="1.9"/>`).join('')}</g>`,
 Square:`<rect ${s} x="-8" y="-8" width="16" height="16"/>`,
 Hold:`<path ${s} d="M-11 6L11-5"/><path ${s} style="color:#E2685D" d="M-6-8L7 9"/>`,
 Charge:`<path ${s} d="M-11 3L7-9M-7 8L11-4"/><path fill="currentColor" d="M5-11l6-1-3 5zM9-6l6-1-3 5z"/>`,
 Cancel:`<path ${s} d="M-7-7L7 7M7-7L-7 7"/>`,
 Closer:`<path ${s} d="M-12 0h8M-7-4l3 4-3 4M12 0h-8M7-4l-3 4 3 4"/>`,
 Wider:`<path ${s} d="M-4 0h-8M-9-4l-3 4 3 4M4 0h8M9-4l3 4-3 4"/>`,
 Fire:`<path ${s} stroke-width="3" d="M-15 8L8-5"/><path fill="#F6C85A" d="M9-6l3-9 2 6 7-2-4 6 6 4-8 0-1 6z"/>`,
 Pistol:`<path ${s} d="M-13-5H7a5 5 0 0 1 5 5l2 9h-6l-3-7H-3M-13-5v4h9M-1 2c0 4 5 4 5 0"/>`,
 Sword:`<path ${s} d="M-12-10C-2-9 6-3 10 6M10 6l3 6M5 8c2-4 6-5 9-3"/>`,
 Spyglass:`<path ${s} d="M-13 5l3 5 8-4-3-6zM-5 0l6-4 3 5-6 4M1-4l7-5 3 5-7 5"/>`,
 Away:`<path ${s} d="M-9-6v9h16M2-2l5 5-5 5"/>`,
 Jump:`<path ${s} stroke-width="3" d="M0 8V-8M-7-1l7-7 7 7M-6 12H6"/>`,
 Check:`<path ${s} stroke-width="3.4" d="M-12 1l8 8L12-9"/>`,
};
function dial(o){
 const n=o.items.length,st=(A0-A1)/n;let g='';
 g+=`<circle cx="${CX}" cy="${CY}" r="${RO}" fill="${L}" fill-opacity=".72"/>`;
 g+=`<circle cx="${CX}" cy="${CY}" r="${RO}" fill="none" stroke="${B}" stroke-width="1.6"/>`;
 o.items.forEach((it,i)=>{const a=A0-st*i,b=a-st,m=(a+b)/2,[x,y]=pt(111,m);
  if(it.on) g+=`<path d="${sector(a,b,RI+7,RO-1)}" fill="${P}"/>`;
  if(i>0){const[p,q]=pt(RI+14,a),[u,v]=pt(RO-8,a);g+=`<path d="M${p} ${q}L${u} ${v}" stroke="${B}" stroke-opacity=".38" stroke-width="1"/>`}
  g+=`<g color="${it.on?L:P}" transform="translate(${x} ${y-7})">${I[it.i]}</g><text x="${x}" y="${y+19}" text-anchor="middle" font-family="EB Garamond" font-weight="600" font-size="13.5" fill="${it.on?L:P}">${it.t||it.i}</text>`});
 // heart
 g+=`<circle cx="${CX}" cy="${CY}" r="${RI}" fill="${o.heartFill}" stroke="${L}" stroke-width="4"/>`;
 g+=`<circle cx="${CX}" cy="${CY}" r="${RI-4}" fill="none" stroke="#0008" stroke-width="5"/>`;
 if(o.p>=1) g+=`<circle cx="${CX}" cy="${CY}" r="${RI-4}" fill="none" stroke="${B}" stroke-width="5"/>`;
 else if(o.p>0) g+=`<path d="${arc(RI-4,90,90-360*o.p)}" fill="none" stroke="${B}" stroke-width="5" stroke-linecap="round"/>`;
 g+=o.heart; return g;}
const T=(x,y,t,z,f='Bodoni Moda',w=700,c=P,a='middle')=>`<text x="${x}" y="${y}" text-anchor="${a}" font-family="${f}" font-weight="${w}" font-size="${z}" fill="${c}">${t}</text>`;
const heartFire=`<g color="${P}" transform="translate(${CX} ${CY-9})">${I.Fire}</g>`+T(CX,CY+21,'Fire',17);
const heartLoad=T(CX,CY+4,'9 s',25)+T(CX,CY+21,'loading',13.5,'EB Garamond',600);
const heartOk=`<g color="${P}" transform="translate(${CX} ${CY-7})">${I.Check}</g>`+T(CX,CY+24,'Place',16);
function top(){ // one strip, hanging from the top edge
 return `<path d="M270 0H574L564 30Q562 34 557 34H287Q282 34 280 30Z" fill="${L}" fill-opacity=".8"/>
 <path d="M274 0H382V31H289Q284 31 282.500 27Z" fill="${R}"/><path d="M570 0H462V31H555Q560 31 561.500 27Z" fill="${BL}"/>
 <path d="M270 0L280 30Q282 34 287 34H557Q562 34 564 30L574 0" fill="none" stroke="${B}" stroke-width="1.400"/>`
 +T(328,23,'492',19)+T(422,24,'13:34',21)+T(516,23,'492',19)}
function men(n){ // the regiment's own tag, on the dial's rim
 return `<path d="M${CX-RO-2} ${390-34}H${CX-RO-92}Q${CX-RO-98} ${356} ${CX-RO-98} ${362}V390H${CX-RO+14}Z" fill="${L}" fill-opacity=".8"/><path d="M${CX-RO-2} 356H${CX-RO-92}Q${CX-RO-98} 356 ${CX-RO-98} 362V390" fill="none" stroke="${B}" stroke-width="1.400"/>`+T(CX-RO-88,380,n,21,'Bodoni Moda',700,B,'start')+T(CX-RO-58,380,'of 40 men',14,'EB Garamond',600,P,'start')}
const roblox=`<g opacity=".95"><circle cx="69" cy="26" r="17" fill="#fff"/><rect x="63" y="20" width="12" height="12" fill="#222" transform="rotate(14 69 26)"/><rect x="92" y="9" width="72" height="34" rx="17" fill="#fff"/><path d="M104 20h15M104 26h15M104 32h15" stroke="#222" stroke-width="2"/><circle cx="144" cy="26" r="8" fill="none" stroke="#222" stroke-width="2"/></g>`;
const stick=`<circle cx="140" cy="300" r="42" fill="#000" fill-opacity=".14" stroke="#fff" stroke-opacity=".3" stroke-width="1.500"/><circle cx="140" cy="300" r="19" fill="#fff" fill-opacity=".34"/>`;

const FX=782,FY=322;
const sh='style="filter:drop-shadow(0 1px 2px #000b)"';
const btn=(x,y,r,i,o={})=>`<circle cx="${x}" cy="${y}" r="${r}" fill="${o.on?P:'#0b0d10'}" fill-opacity="${o.on?1:.38}" stroke="${P}" stroke-opacity=".55" stroke-width="1.2"/><g color="${o.on?L:P}" transform="translate(${x} ${y}) scale(${o.s||.8})">${I[i]}</g>`;
const lab=(x,y,t,c=P)=>`<text ${sh} x="${x}" y="${y}" text-anchor="middle" font-family="EB Garamond" font-weight="600" font-size="13" fill="${c}">${t}</text>`;
const fire=(p,t)=>`<circle cx="${FX}" cy="${FY}" r="36" fill="${p>=1?R:'#0b0d10'}" fill-opacity="${p>=1?.92:.5}"/><circle cx="${FX}" cy="${FY}" r="36" fill="none" stroke="#000" stroke-opacity=".35" stroke-width="4"/>`+(p>=1?`<circle cx="${FX}" cy="${FY}" r="36" fill="none" stroke="${B}" stroke-width="4"/><g color="${P}" transform="translate(${FX} ${FY+2}) scale(1.15)">${I.Fire}</g>`:`<path d="M${FX} ${FY-36}A36 36 0 ${p>.5?1:0} 1 ${FX+36*Math.sin(2*Math.PI*p)} ${FY-36*Math.cos(2*Math.PI*p)}" fill="none" stroke="${B}" stroke-width="4" stroke-linecap="round"/>`+T(FX,FY+9,t,25));
I.Position=`<path ${s} d="M-5 11V-11L8-6L-5-1M-11 11H1"/>`;
I.Orders=`<path ${s} d="M-9-7H9M-9 0H9M-9 7H9"/>`;
const strip0=top(); const strip=`<g transform="translate(422 0) scale(.74) translate(-422 0)">${strip0}</g>`; top=()=>strip;
const men3=n=>`<g ${sh}>${T(FX,379,n+' men',14,'EB Garamond',600)}</g>`;
const rest=(p,t,n,open)=>fire(p,t)+btn(786,246,25,'Jump')+btn(722,270,22,'Position',{s:.72})+btn(708,328,22,open?'Cancel':'Orders',{s:.72,on:open})+men3(n);
const names=[['Follow'],['Line'],['Hold','Hold fire'],['Charge']];
const row=names.map(([i,t],k)=>{const x=462+k*58;return btn(x,322,22,i,{s:.74})+lab(x,358,t||i)}).join('');
const weap=['Pistol','Sword','Spyglass'].map((i,k)=>btn(372+k*50,356,20,i,{s:.66})).join('');
const states={'p1-ready':rest(1,'',32),'p2-orders':rest(.55,'9',32,true)+row,'p3-weapons':rest(1,'',32)+weap};
(async()=>{const b=await chromium.launch();const p=await b.newPage({viewport:{width:844,height:390},deviceScaleFactor:2});
for(const k in states){await p.setContent(`<link href="https://fonts.googleapis.com/css2?family=Bodoni+Moda:wght@700&family=EB+Garamond:wght@600&display=block" rel="stylesheet"><style>body{margin:0;background:#000}</style><svg width="844" height="390" viewBox="0 0 844 390"><image href="${bg}" ${k.startsWith("o4")?'x="-1100" y="-300" width="3109" height="1635"':'x="-22" y="-47" width="888" height="467"'}/>${roblox}${stick}${top()}${states[k]}</svg>`,{waitUntil:'networkidle'});await p.evaluate(()=>document.fonts.ready);await p.screenshot({path:k+'.png'})}
await b.close()})();
