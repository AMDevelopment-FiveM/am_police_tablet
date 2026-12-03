'use strict';
class TabletMap {
  static saved = { x: 130, y: -1200, zoom: .17 };
  constructor(container, data, config, onPick) {
    this.container=container;this.canvas=document.createElement('canvas');container.prepend(this.canvas);
    this.ctx=this.canvas.getContext('2d');this.data=data;this.config=config;this.onPick=onPick;
    this.view={...TabletMap.saved};this.filters={alerts:true,units:true,cameras:true};this.points=[];this.drawMode=false;this.hits=[];this.style='grid';this.art={};
    if(config?.useLocalArtwork===true){
      this.art={atlas:new Image(),satellite:new Image()};
      const preferred=localStorage.getItem('mdt:mapstyle');
      if(['atlas','satellite','grid'].includes(preferred))this.style=preferred;
    }
    this.observer=new ResizeObserver(()=>this.resize());this.observer.observe(container);
    this.load=()=>this.render();
    for(const image of Object.values(this.art))image.addEventListener('load',this.load);
    if(this.art.atlas){this.art.atlas.src='assets/map.webp';this.art.satellite.src='assets/satellite.webp'}
    this.canvas.addEventListener('wheel',e=>{e.preventDefault();const world=this.world(e.offsetX,e.offsetY);this.view.zoom=Math.max(.025,Math.min(1.2,this.view.zoom*Math.exp(-e.deltaY*.001)));const moved=this.world(e.offsetX,e.offsetY);this.view.x+=world.x-moved.x;this.view.y+=world.y-moved.y;this.save();this.render()},{passive:false});
    this.canvas.addEventListener('pointerdown',e=>{this.start={x:e.offsetX,y:e.offsetY,view:{...this.view},moved:false};this.canvas.setPointerCapture(e.pointerId)});
    this.canvas.addEventListener('pointermove',e=>{if(!this.start)return;const dx=e.offsetX-this.start.x,dy=e.offsetY-this.start.y;if(Math.hypot(dx,dy)>5)this.start.moved=true;if(this.start.moved&&!this.drawMode){this.view.x=this.start.view.x-dx/this.view.zoom;this.view.y=this.start.view.y+dy/this.view.zoom;this.save();this.render()}});
    this.canvas.addEventListener('pointerup',e=>{if(!this.start)return;const moved=this.start.moved;this.start=null;if(moved)return;if(this.drawMode){this.points.push(this.world(e.offsetX,e.offsetY));this.render();return}const hit=this.hits.find(h=>Math.hypot(e.offsetX-h.x,e.offsetY-h.y)<17);if(hit)this.onPick(hit)});
    this.resize();
  }
  resize(){const r=this.container.getBoundingClientRect();this.w=r.width;this.h=r.height;const dpr=window.devicePixelRatio||1;this.canvas.width=r.width*dpr;this.canvas.height=r.height*dpr;this.ctx.setTransform(dpr,0,0,dpr,0,0);this.render()}
  pixel(x,y){return {x:this.w/2+(x-this.view.x)*this.view.zoom,y:this.h/2-(y-this.view.y)*this.view.zoom}}
  world(x,y){return {x:this.view.x+(x-this.w/2)/this.view.zoom,y:this.view.y-(y-this.h/2)/this.view.zoom}}
  save(){TabletMap.saved={...this.view}}
  center(c){this.view.x=c.x;this.view.y=c.y;this.save();this.render()}
  update(data){this.data=data;this.render()}
  drawLine(points,color,polygon=false){if(!points?.length)return;const ctx=this.ctx;ctx.beginPath();points.forEach((p,i)=>{const a=this.pixel(p.x,p.y);i?ctx.lineTo(a.x,a.y):ctx.moveTo(a.x,a.y)});if(polygon)ctx.closePath();ctx.strokeStyle=color;ctx.lineWidth=2;ctx.stroke();if(polygon){ctx.fillStyle=color+'22';ctx.fill()}}
  marker(coords,color,glyph,type,data){if(!coords)return;const p=this.pixel(coords.x,coords.y);if(p.x<-25||p.x>this.w+25||p.y<-25||p.y>this.h+25)return;const ctx=this.ctx;ctx.beginPath();ctx.arc(p.x,p.y,13,0,Math.PI*2);ctx.fillStyle='#0d1c21';ctx.fill();ctx.strokeStyle=color;ctx.lineWidth=2;ctx.stroke();ctx.fillStyle=color;ctx.font='900 12px "Font Awesome 6 Free"';ctx.textAlign='center';ctx.textBaseline='middle';ctx.fillText(glyph,p.x,p.y);this.hits.push({...p,type,data})}
  drawGrid(){
    const ctx=this.ctx,w=this.w,h=this.h,zoom=this.view.zoom;
    const bg=ctx.createLinearGradient(0,0,w,h);
    bg.addColorStop(0,'#1a2631');bg.addColorStop(1,'#12202a');
    ctx.fillStyle=bg;ctx.fillRect(0,0,w,h);
    let step=250;while(step*zoom<30)step*=2;
    const min=this.world(0,h),max=this.world(w,0);
    ctx.font='10px Inter, sans-serif';ctx.textBaseline='top';
    function line(x1,y1,x2,y2,major){
      ctx.beginPath();ctx.strokeStyle=major?'#3e566a':'#2a3c4a';ctx.lineWidth=1;
      ctx.moveTo(x1,y1);ctx.lineTo(x2,y2);ctx.stroke();
    }
    for(let x=Math.ceil(min.x/step)*step;x<=max.x;x+=step){
      const p=this.pixel(x,0).x,major=x%(step*2)===0;
      line(p,0,p,h,major);
      if(major){ctx.textAlign='left';ctx.fillStyle='#a1b7c8';ctx.fillText(String(x),p+4,7)}
    }
    for(let y=Math.ceil(min.y/step)*step;y<=max.y;y+=step){
      const p=this.pixel(0,y).y,major=y%(step*2)===0;
      line(0,p,w,p,major);
      if(major){ctx.textAlign='left';ctx.fillStyle='#a1b7c8';ctx.fillText(String(y),7,p+4)}
    }
    ctx.textAlign='right';ctx.fillStyle='#bfd0dd';ctx.fillText('N ↑',w-14,12);
  }
  render(){if(!this.w||!this.h)return;const ctx=this.ctx;ctx.clearRect(0,0,this.w,this.h);
    const m=this.config||{originX:4096,originY:5525,scale:.66,size:8192};
    const image=this.art[this.style];
    if(image?.complete&&image.naturalWidth&&m.originX&&m.originY&&m.scale&&m.size){const sy=m.scaleY||m.scale;const top=this.pixel(-m.originX/m.scale,m.originY/sy);const width=m.size/m.scale*this.view.zoom,height=m.size/sy*this.view.zoom;ctx.save();if(this.style==='satellite')ctx.filter='brightness(.9) saturate(.95)';ctx.drawImage(image,top.x,top.y,width,height);ctx.restore()}
    else this.drawGrid();
    this.hits=[];
    for(const d of this.data.drawings||[])this.drawLine(d.payload.points,d.payload.color||'#15dab1',d.payload.shape==='polygon');
    if(this.filters.alerts)for(const a of this.data.alerts||[]){const c=a.payload.coords;if(a.payload.priority==='high'&&c){const p=this.pixel(c.x,c.y);ctx.beginPath();ctx.arc(p.x,p.y,33,0,Math.PI*2);ctx.fillStyle='#ff596821';ctx.fill()}this.marker(c,a.payload.priority==='high'?'#ff5968':a.payload.priority==='low'?'#15d9a4':'#f8bd54','\uf071','alert',a)}
    if(this.filters.units)for(const u of this.data.units||[])this.marker(u.coords,'#15d9a4','\uf1b9','unit',u);
    if(this.filters.cameras)for(const c of this.data.cameras||[])this.marker(c,c.online?'#70b7ef':'#839099','\uf030','camera',c);
    if(this.points.length){this.drawLine(this.points,'#15d9a4',false);for(const v of this.points){const p=this.pixel(v.x,v.y);ctx.beginPath();ctx.arc(p.x,p.y,3,0,Math.PI*2);ctx.fillStyle='#15d9a4';ctx.fill()}}
  }
  destroy(){this.observer.disconnect();for(const image of Object.values(this.art))image.removeEventListener('load',this.load);this.canvas.remove()}
}
window.TabletMap=TabletMap;
