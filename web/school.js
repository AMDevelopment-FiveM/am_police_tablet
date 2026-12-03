'use strict';
(() => {
 const panel=document.querySelector('#school-portal'),dock=document.querySelector('#school-dock');
 let active=false,embedded=false,cleanup,data,current;
 function stopPanel(){
  if(cleanup){cleanup();cleanup=null}
  if(current==='career')window.PoliceCareerUI.unmount();
 }
 function hide(){
  stopPanel();active=false;embedded=false;data=null;current=null;
  panel.classList.add('hidden');panel.classList.remove('school-embedded');
  dock.appendChild(panel);panel.innerHTML='';
 }
 function draw(view=(demo?'education':'training')){
  stopPanel();current=view;
  panel.innerHTML=`<header class="school-head"><div><small>RIGSPOLITIET · POLITISKOLE</small><h1>Politiskolen</h1></div>
    <div class="actions"><button type="button" class="btn" data-academy="training">Træningsplan</button>
    <button type="button" class="btn" data-academy="education">Uddannelseskort</button>
    <button type="button" class="btn" data-academy="career">Andre opslag</button>
    <button type="button" class="btn" data-academy="close">${embedded?'Tilbage til MDT':'Luk'}</button></div></header>
   <div class="school-content">${data?.student?'<p>Du er allerede elev. Du skal ikke søge ind igen. Hold øje med træningsplanen, til din træner lægger en tid op.</p>':''}<div data-academy-content></div></div>`;
  const content=panel.querySelector('[data-academy-content]');
  if(demo&&view!=='education'){content.innerHTML='<p>Brug Uddannelseskort for at se eksemplet. Træningsplan og opslag kræver FiveM.</p>';return}
  if(view==='career')window.PoliceCareerUI.mount(content);
  else if(view==='education')cleanup=window.PoliceEducationUI.mount(content);
  else cleanup=window.PoliceTrainingUI.mount(content);
 }
 panel.addEventListener('click',e=>{
  const button=e.target.closest('[data-academy]');
  if(!button)return;
  if(button.dataset.academy==='close'){if(embedded)openTab('overview');else native('close').then(hide).catch(()=>{})}
  else draw(button.dataset.academy);
 });
 window.PoliceSchoolPortal={
  mount(container,school){hide();active=true;embedded=true;data=school;container.appendChild(panel);panel.classList.add('school-embedded');panel.classList.remove('hidden');draw()},
  unmountEmbedded(){if(embedded)hide()},
  limitedOpen(){return active&&!embedded}
 };
 window.addEventListener('message',e=>{
  if(e.data?.type==='schoolOpen'){
   hide();active=true;data=e.data.data;panel.classList.remove('hidden');draw();
  }else if(['close','open'].includes(e.data?.type))hide();
  else if(e.data?.type==='forceLogout'&&embedded)hide();
  else if(e.data?.type==='schoolRoleChanged'&&active){
   api('schoolSelf').then(next=>{if(active){data=next;draw(current||'training')}}).catch(()=>{if(active){if(embedded)hide();else native('close').then(hide).catch(hide)}});
  }
 });
})();
