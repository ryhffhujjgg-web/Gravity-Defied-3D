/*
 * GPL-2.0-derived JavaScript port of rgimad/gravity_defied_cpp GamePhysics.
 * Upstream: https://github.com/rgimad/gravity_defied_cpp
 * Original Gravity Defied branding and game data remain separately owned.
 *
 * Directly ported: method_27 node/mass initialization, method_35 lean/brake
 * parameters, method_40 force accumulation and centre-velocity limiting,
 * method_42 constraint forces, method_43/44 integration staging, method_45
 * two-stage integration, and the fixed-point helpers from MathF16.
 * LevelLoader collision response is still an adapter, not yet exact.
 */
(function(root){
'use strict';
const ONE=65536,abs=Math.abs,clamp=(v,a,b)=>Math.max(a,Math.min(b,v));
const f16=v=>Math.round(v*ONE),real=v=>v/ONE;
const mul=(a,b)=>Number((BigInt(Math.trunc(a))*BigInt(Math.trunc(b)))>>16n);
const div=(a,b)=>b===0?0:Number((BigInt(Math.trunc(a))<<32n)/BigInt(Math.trunc(b))>>16n);
function maxAbs(x,y){const ax=abs(x),ay=abs(y),hi=Math.max(ax,ay),lo=Math.min(ax,ay);return mul(64448,hi)+mul(28224,lo);}
const LEAGUES=[
[19660,19660,1114112,52428800,3276800,327,0,32768,327680,19660800],
[32768,32768,1114112,65536000,3276800,6553,26214,26214,327680,19660800],
[32768,32768,1310720,75366400,3473408,6553,26214,39321,327680,21626880],
[32768,32768,1441792,78643200,3538944,6553,26214,65536,1310720,21626880]
];
const LINK_PAIRS=[[0,2],[0,1],[2,4],[1,3],[0,3],[0,4],[3,4],[5,3],[5,4],[5,0]];
class GravityDefiedPhysics{
 constructor(o={}){this.league=clamp(o.league??1,0,3);this.terrainHeight=o.terrainHeight??(()=>null);this.onContact=o.onContact??null;this.onCrash=o.onCrash??null;this.input={gas:false,brake:false,back:false,forward:false};this.reset(o.x??0,o.y??0);}
 _state(x,y){return{x,y,angle:0,field382:0,field383:0,field384:0,field385:0,field386:0,field387:0,grounded:false};}
 reset(x=0,y=0){
  const p=this.p=LEAGUES[this.league];[this.motoParam1,this.motoParam2,this.motoParam3,this.motoParam4,this.motoParam5,this.motoParam6,this.motoParam7,this.motoParam8,this.motoParam9,this.motoParam10]=p;
  this.field7=1310;this.field8=1638400;this.field9=45875;this.field10=13107;this.field11=39321;this.field14=1310720;this.field16=262144;this.field19=6553;
  this.field31=0;this.field37=32768;this.field39=0;this.field35=false;this.field36=false;this.field68=false;this.index01=0;this.index10=1;this.crashed=false;
  const specs=[[360448,0,0,1,0],[98304,229376,0,0,0],[360448,-229376,0,0,21626],[229376,131072,196608,1,0],[229376,-131072,196608,1,0],[294912,0,327680,2,0]];
  this.nodes=specs.map(([m,dx,dy,type,radius])=>{const mass=Number(((281474976710656n/BigInt(m))>>16n)*BigInt(this.field14)>>16n);const xx=f16(x)+dx,yy=f16(y)+dy;return{type,radius:[114688,65536,32768][type],mass,initialRadius:radius,states:Array.from({length:6},()=>this._state(xx,yy))};});
  const ys=[229376,229376,219814,219814,236293,236293,262144,185363,185363,327680];
  this.links=LINK_PAIRS.map(([a,b],i)=>({a,b,x:this.motoParam10,y:ys[i],angle:this.field16}));
  this.links[3].angle=mul(this.field16,45875);
  this.links[2].x=this.links[3].x=mul(6553,this.motoParam10);
  this.links[7].x=this.links[8].x=this.links[9].x=mul(72089,this.motoParam10);
  this.angle=0;this.speed=0;return this.snapshot();
 }
 setInput(v={}){this.input={gas:!!v.gas,brake:!!v.brake,back:!!v.back,forward:!!v.forward};}
 _method42(link,slot,scale=ONE){
  const a=this.nodes[link.a].states[slot],b=this.nodes[link.b].states[slot];
  let dx=a.x-b.x,dy=a.y-b.y,len=maxAbs(dx,dy);if(abs(len)<3)return;
  dx=div(dx,len);dy=div(dy,len);
  const stretch=len-link.y;
  let fx=mul(dx,mul(stretch,link.x)),fy=mul(dy,mul(stretch,link.x));
  const dvx=a.field382-b.field382,dvy=a.field383-b.field383;
  const along=mul(mul(dx,dvx)+mul(dy,dvy),link.angle);
  fx=mul(fx+mul(dx,along),scale);fy=mul(fy+mul(dy,along),scale);
  a.field385-=fx;a.field386-=fy;b.field385+=fx;b.field386+=fy;
 }
 _method40(slot){
  for(let i=0;i<6;i++){const s=this.nodes[i].states[slot];s.field385=0;s.field386=-div(this.field8,this.nodes[i].mass);s.field387=0;}
  if(!this.field35)for(let i=0;i<4;i++)this._method42(this.links[i],slot);
  for(let i=4;i<10;i++)this._method42(this.links[i],slot);
  const rear=this.nodes[2].states[slot];this.field31=mul(this.field31,ONE-this.field19);rear.field387=this.field31;
  rear.field384=clamp(rear.field384,-this.motoParam3,this.motoParam3);
  let sx=0,sy=0;for(let i=0;i<6;i++){sx+=this.nodes[i].states[slot].field382;sy+=this.nodes[i].states[slot].field383;}
  const cx=div(sx,393216),cy=div(sy,393216);
  let radius=0;
  for(let i=0;i<6;i++){const s=this.nodes[i].states[slot],dx=s.field382-cx,dy=s.field383-cy;radius=maxAbs(dx,dy);if(radius>1966080){s.field382-=div(dx,radius);s.field383-=div(dy,radius);}}
  const signY=this.nodes[2].states[slot].y-this.nodes[0].states[slot].y>=0?1:-1;
  const signV=this.nodes[2].states[slot].field382-this.nodes[0].states[slot].field382>=0?1:-1;
  this.field39=signY*signV>0?radius:-radius;
 }
 _method35(){
  if(this.field35)return;
  const rear=this.nodes[1].states[this.index01],front=this.nodes[2].states[this.index01];
  let dx=rear.x-front.x,dy=rear.y-front.y,scale=maxAbs(dx,dy)||1;
  dx=div(dx,scale);dy=div(dy,scale);
  if(this.input.gas&&this.field31>=-this.motoParam4)this.field31-=this.motoParam5;
  if(this.input.brake){
   this.field31=0;
   for(const i of [1,2]){const s=this.nodes[i].states[this.index01];s.field384=mul(s.field384,ONE-this.motoParam6);if(s.field384<6553)s.field384=0;}
  }
  const base=[11915,43690,11915,18724,18724,14563];
  if(this.input.back){base[0]=18724;base[2]=10082;base[4]=14563;}
  else if(this.input.forward){base[0]=18724;base[1]=26214;base[3]=14563;}
  for(let i=0;i<6;i++)this.nodes[i].mass=mul(base[i],this.field14);
  if((this.input.back&&this.field39>-this.motoParam9)||(this.input.forward&&this.field39<this.motoParam9)){
   const fade=(this.input.back&&this.field39<0)||(this.input.forward&&this.field39>0)?clamp(div(this.motoParam9-abs(this.field39),this.motoParam9),0,ONE):ONE;
   const strength=mul(this.motoParam8,fade),vx=mul(-dy,strength),vy=mul(dx,strength),ux=mul(dx,strength),uy=mul(dy,strength);
   const n4=this.nodes[4].states[this.index01],n3=this.nodes[3].states[this.index01],n5=this.nodes[5].states[this.index01];
   if(this.input.back){n4.field382-=vx;n4.field383-=vy;n3.field382+=vx;n3.field383+=vy;n5.field382-=ux;n5.field383-=uy;}
   else{n4.field382+=vx;n4.field383+=vy;n3.field382-=vx;n3.field383-=vy;n5.field382+=ux;n5.field383+=uy;}
   if(this.input.back)this.field37=Math.max(0,this.field37-(this.field37>32768?1638:3276));
   else this.field37=Math.min(ONE,this.field37+(this.field37>32768?1638:3276));
  }else if(this.field37<26214)this.field37=Math.min(26214,this.field37+3276);
  else if(this.field37>39321)this.field37=Math.max(39321,this.field37-3276);
  else this.field37=32768;
 }
 _method43(src,dst,time){
  for(let i=0;i<6;i++){const a=this.nodes[i].states[src],b=this.nodes[i].states[dst],massTime=mul(time,this.nodes[i].mass);
   b.x=mul(a.field382,time);b.y=mul(a.field383,time);
   b.field382=mul(a.field385,massTime);b.field383=mul(a.field386,massTime);
  }
 }
 _method44(dst,base,half){
  for(let i=0;i<6;i++){const a=this.nodes[i].states[base],b=this.nodes[i].states[half],c=this.nodes[i].states[dst];
   c.x=a.x+(b.x>>1);c.y=a.y+(b.y>>1);c.field382=a.field382+(b.field382>>1);c.field383=a.field383+(b.field383>>1);
  }
 }
 _method45(time){
  const a=this.index01,b=this.index10;
  this._method40(a);this._method43(a,2,time);this._method44(4,a,2);
  this._method40(4);this._method43(4,3,time>>1);this._method44(4,a,3);
  this._method44(b,a,2);this._method44(b,b,3);
  for(const i of [1,2]){const s=this.nodes[i].states[a],d=this.nodes[i].states[b];d.angle=s.angle+mul(time,s.field384);d.field384=s.field384+mul(time,mul(this.nodes[i].initialRadius,s.field387));}
 }
 _collisionResponse(index,s,nx,ny){
  s.x+=mul(nx,3276);s.y+=mul(ny,3276);
  const length=maxAbs(nx,ny)||ONE;nx=div(nx,length);ny=div(ny,length);
  let f9=this.field9,f10=this.field10,f11=this.field11,p1=this.motoParam1,p2=this.motoParam2;
  if(this.input.brake&&(index===1||index===2)&&s.field384<6553){
   f9-=this.motoParam7;f10=13107;f11=39321;p1=26214-this.motoParam7;p2=26214-this.motoParam7;
  }
  const vx=s.field382,vy=s.field383;
  const normalSpeed=-(mul(vx,nx)+mul(vy,ny));
  const tangentSpeed=-(mul(vx,-ny)+mul(vy,nx));
  const angular=mul(f9,s.field384)-mul(f10,div(tangentSpeed,this.nodes[index].radius));
  const tangent=mul(p1,tangentSpeed)-mul(f11,mul(s.field384,this.nodes[index].radius));
  const normal= -mul(p2,normalSpeed);
  s.field384=angular;
  s.field382=mul(-tangent,-ny)+mul(-normal,nx);
  s.field383=mul(-tangent,nx)+mul(-normal,ny);
 }
 _terrain(slot){
  // The original LevelLoader tests each circle against nearby track segments.
  // This adapter accepts either a height number or {height,slope}; exact
  // segment range selection is supplied by the game's terrain sampler.
  for(let i=0;i<6;i++){
   if(i===3||i===4)continue;
   const s=this.nodes[i].states[slot],sample=this.terrainHeight(real(s.x),i);
   if(sample==null)continue;
   const height=typeof sample==='number'?sample:sample.height;
   const slope=typeof sample==='number'?0:(sample.slope||0);
   if(!Number.isFinite(height))continue;
   const nx=f16(-slope/Math.sqrt(1+slope*slope)),ny=f16(1/Math.sqrt(1+slope*slope));
   const gap=real(s.y)-height,dist=gap/Math.sqrt(1+slope*slope);
   const radius=this.nodes[i].radius;
   const outer=mul((radius+19660)>>1,(radius+19660)>>1);
   const inner=mul((radius-19660)>>1,(radius-19660)>>1);
   const distSq=mul(f16(dist),f16(dist));
   const inward=mul(nx,s.field382)+mul(ny,s.field383)<0;
   if(distSq<outer){
    s.grounded=true;
    if(inward){
     if(distSq<inner){if(i===5)this.field36=true;else this.crashed=true;continue;}
     this._collisionResponse(i,s,nx,ny);
     if(this.onContact)this.onContact({node:i,x:real(s.x),y:height,normal:{x:real(nx),y:real(ny)}});
     if(i===5)this.field36=true;
    }
   }else s.grounded=false;
  }
 }
 step(seconds=1/60){
  if(this.crashed)return this.snapshot();
  this._method35();
  const ticks=clamp(Math.round(seconds*ONE),0,this.field7),old=this.index01,other=this.index10;
  this._method45(ticks);this._terrain(other);
  this.index01=other;this.index10=old;
  const s=this.nodes.map(n=>n.states[this.index01]),front=s[1],rear=s[2],frame=s[0],rider=s[5];
  this.speed=real((front.field382+rear.field382)>>1);
  this.angle=Math.atan2(real(frame.x-rider.x),real(rider.y-frame.y));
  const dx=front.x-rear.x,dy=front.y-rear.y,wheelSpan=mul(dx,dx)+mul(dy,dy);
  if(this.field36||wheelSpan<983040||wheelSpan>4587520||Math.abs(this.angle)>2.9){this.crashed=true;if(this.onCrash)this.onCrash(this.snapshot());}
  return this.snapshot();
 }
 snapshot(){const n=this.nodes.map(v=>v.states[this.index01]);return{nodes:n.map(s=>({x:real(s.x),y:real(s.y),vx:real(s.field382),vy:real(s.field383),grounded:s.grounded})),frame:{x:real(n[0].x),y:real(n[0].y)},frontWheel:{x:real(n[1].x),y:real(n[1].y)},rearWheel:{x:real(n[2].x),y:real(n[2].y)},frontAngle:real(n[1].angle),rearAngle:real(n[2].angle),angle:this.angle||0,speed:this.speed||0,crashed:this.crashed};}
}
root.GravityDefiedPhysics=GravityDefiedPhysics;
})(typeof window!=='undefined'?window:globalThis);
