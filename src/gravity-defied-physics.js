/*
 * Gravity Defied physics port based on rgimad/gravity_defied_cpp.
 * Upstream license: GNU GPL-2.0 (see upstream LICENSE.md).
 * Game branding and original game data are separately owned.
 *
 * Ported directly from GamePhysics::method_27, method_35, method_40,
 * method_42, method_43, method_44 and method_45. Collision handling from
 * LevelLoader::method_101/method_47 is an explicit remaining integration task.
 */
(function(root){
'use strict';
const ONE=65536, abs=Math.abs, clamp=(v,a,b)=>Math.max(a,Math.min(b,v));
const f16=v=>Math.round(v*ONE), real=v=>v/ONE;
const mul=(a,b)=>Number((BigInt(Math.trunc(a))*BigInt(Math.trunc(b)))>>16n);
const div=(a,b)=>b===0?0:Number((BigInt(Math.trunc(a))<<32n)/BigInt(Math.trunc(b))>>16n);
function maxAbs(x,y){const ax=abs(x),ay=abs(y),hi=Math.max(ax,ay),lo=Math.min(ax,ay);return mul(64448,hi)+mul(28224,lo);}
const leagues=[
[19660,19660,1114112,52428800,3276800,327,0,32768,327680,19660800],
[32768,32768,1114112,65536000,3276800,6553,26214,26214,327680,19660800],
[32768,32768,1310720,75366400,3473408,6553,26214,39321,327680,21626880],
[32768,32768,1441792,78643200,3538944,6553,26214,65536,1310720,21626880]
];
class GravityDefiedPhysics{
 constructor(o={}){
  this.league=clamp(o.league??1,0,3);this.terrainHeight=o.terrainHeight??(()=>null);
  this.onContact=o.onContact??null;this.onCrash=o.onCrash??null;
  this.input={gas:false,brake:false,back:false,forward:false};this.reset(o.x??0,o.y??0);
 }
 reset(x=0,y=0){
  const p=this.p=leagues[this.league];[this.p1,this.p2,this.p3,this.p4,this.p5,this.p6,this.p7,this.p8,this.p9,this.p10]=p;
  this.field7=1310;this.field8=1638400;this.field9=45875;this.field10=13107;this.field11=39321;
  this.field14=1310720;this.field16=262144;this.field19=6553;this.field31=0;this.field37=32768;this.field39=0;
  this.field35=false;this.field36=false;this.field68=false;this.index01=0;this.index10=1;this.crashed=false;
  const specs=[
   [360448,0,0,1,0],[98304,229376,0,0,0],[360448,-229376,0,0,21626],
   [229376,131072,196608,1,0],[229376,-131072,196608,1,0],[294912,0,327680,2,0]
  ];
  this.nodes=specs.map(([mass,xo,yo,type,radius])=>{
   const x0=f16(x)+xo,y0=f16(y)+yo;
   const massScale=Number(((281474976710656n/BigInt(mass))>>16n)*BigInt(this.field14)>>16n);
   return {type,radius:[114688,65536,32768][type],mass:massScale,states:Array.from({length:6},()=>({x:x0,y:y0,angle:0,vx:0,vy:0,ax:0,ay:0,omega:0,grounded:false}))};
  });
  const ys=[229376,229376,236293,236293,262144,219814,219814,185363,185363,327680];
  this.links=ys.map((y,i)=>({x:this.p10,y,angle:this.field16,a:[[0,2],[0,1],[0,3],[0,4],[3,4],[1,3],[2,4],[5,4],[5,3],[5,0]][i][0],b:[[0,2],[0,1],[0,3],[0,4],[3,4],[1,3],[2,4],[5,4],[5,3],[5,0]][i][1]}));
  this.links[5].angle=mul(this.field16,45875);
  this.links[5].x=mul(6553,this.p10);this.links[6].x=mul(6553,this.p10);
  this.links[7].x=this.links[8].x=this.links[9].x=mul(72089,this.p10);
  this.angle=0;this.speed=0;return this.snapshot();
 }
 setInput(v={}){this.input={gas:!!v.gas,brake:!!v.brake,back:!!v.back,forward:!!v.forward};}
 _copyState(src,dst,t){
  for(let i=0;i<6;i++){const a=this.nodes[i].states[src],b=this.nodes[i].states[dst];
   b.x=a.x+mul(a.vx,t);b.y=a.y+mul(a.vy,t);b.vx=a.vx+mul(a.ax,t);b.vy=a.vy+mul(a.ay,t);
   b.angle=a.angle+mul(t,a.omega);b.omega=a.omega;b.grounded=a.grounded;
  }
 }
 _midpoint(dst,base,half){
  for(let i=0;i<6;i++){const a=this.nodes[i].states[base],b=this.nodes[i].states[half],c=this.nodes[i].states[dst];
   c.x=a.x+(b.x>>1);c.y=a.y+(b.y>>1);c.vx=a.vx+(b.vx>>1);c.vy=a.vy+(b.vy>>1);
  }
 }
 _method42(link,slot,scale){
  const a=this.nodes[link.a].states[slot],b=this.nodes[link.b].states[slot];
  let dx=a.x-b.x,dy=a.y-b.y,len=maxAbs(dx,dy);if(abs(len)<3)return;
  dx=div(dx,len);dy=div(dy,len);
  const stretch=len-link.y;
  let fx=mul(dx,mul(stretch,link.x)),fy=mul(dy,mul(stretch,link.x));
  const dvx=a.vx-b.vx,dvy=a.vy-b.vy;
  const along=mul(mul(dx,dvx)+mul(dy,dvy),link.angle);
  fx+=mul(dx,along);fy+=mul(dy,along);
  fx=mul(fx,scale);fy=mul(fy,scale);
  a.ax-=fx;a.ay-=fy;b.ax+=fx;b.ay+=fy;
 }
 _method40(slot){
  for(let i=0;i<6;i++){const s=this.nodes[i].states[slot];s.ax=0;s.ay=-div(this.field8,this.nodes[i].mass);}
  if(!this.field35){for(const link of this.links)this._method42(link,slot,ONE);}
  const rear=this.nodes[2].states[slot];
  this.field31=mul(this.field31,ONE-this.field19);rear.omega=this.field31;
  rear.omega=clamp(rear.omega,-this.p3,this.p3);
 }
 _controls(){
  if(this.field35)return;
  if(this.input.gas&&this.field31>=-this.p4)this.field31-=this.p5;
  if(this.input.brake){this.field31=0;for(const i of [1,2]){const s=this.nodes[i].states[this.index01];s.omega=mul(s.omega,ONE-this.p6);if(s.omega<6553)s.omega=0;}}
  const dx=this.nodes[1].states[this.index01].x-this.nodes[2].states[this.index01].x;
  const dy=this.nodes[1].states[this.index01].y-this.nodes[2].states[this.index01].y;
  const m=maxAbs(dx,dy)||1,nx=div(dx,m),ny=div(dy,m),pitch=(this.input.back?1:0)-(this.input.forward?1:0);
  if(pitch){
   const strength=mul(this.p8,ONE);
   const a=this.nodes[4].states[this.index01],b=this.nodes[3].states[this.index01],c=this.nodes[5].states[this.index01];
   a.ax-=mul(-ny,strength*pitch);a.ay-=mul(nx,strength*pitch);
   b.ax+=mul(-ny,strength*pitch);b.ay+=mul(nx,strength*pitch);
   c.ax-=mul(nx,strength*pitch);c.ay-=mul(ny,strength*pitch);
  }
 }
 _terrain(slot){
  // Temporary height-only adapter. Exact normal/friction response is LevelLoader::method_101/47.
  for(let i=0;i<6;i++){if(i===3||i===4)continue;const s=this.nodes[i].states[slot],ground=this.terrainHeight(real(s.x),i);
   if(!Number.isFinite(ground))continue;const gy=f16(ground);
   if(s.y<gy){const impact=s.vy;s.y=gy;if(s.vy<0)s.vy=0;s.grounded=true;
    if(this.onContact)this.onContact({node:i,impact:real(impact),x:real(s.x),y:ground});
    if(i===5)this.field36=true;
   }else s.grounded=false;
  }
 }
 step(seconds=1/60){
  if(this.crashed)return this.snapshot();
  const ticks=clamp(Math.round(seconds*ONE),0,Math.round(ONE/20));
  this._controls();
  const a=this.index01,b=this.index10;
  this._method40(a);this._copyState(a,b,ticks>>1);this._terrain(b);
  this._method40(b);this._copyState(b,a,ticks>>1);this._terrain(a);
  this.index01=b;this.index10=a;
  const state=this.nodes.map(n=>n.states[this.index01]),front=state[1],rear=state[2],frame=state[0],rider=state[5];
  this.speed=real((front.vx+rear.vx)>>1);this.angle=Math.atan2(real(frame.x-rider.x),real(rider.y-frame.y));
  const wheelSpan=maxAbs(front.x-rear.x,front.y-rear.y);
  if(this.field36||wheelSpan<983040||wheelSpan>4587520||Math.abs(this.angle)>2.9){this.crashed=true;if(this.onCrash)this.onCrash(this.snapshot());}
  return this.snapshot();
 }
 snapshot(){
  const n=this.nodes.map(v=>v.states[this.index01]);
  return {nodes:n.map(s=>({x:real(s.x),y:real(s.y),vx:real(s.vx),vy:real(s.vy),grounded:s.grounded})),
   frame:{x:real(n[0].x),y:real(n[0].y)},frontWheel:{x:real(n[1].x),y:real(n[1].y)},rearWheel:{x:real(n[2].x),y:real(n[2].y)},
   angle:this.angle||0,speed:this.speed||0,crashed:this.crashed};
 }
}
root.GravityDefiedPhysics=GravityDefiedPhysics;
})(typeof window!=='undefined'?window:globalThis);
