'use strict';
(() => {
 const mounts = new WeakMap();
 const cphDate = new Intl.DateTimeFormat('da-DK', {timeZone:'Europe/Copenhagen', dateStyle:'long', timeStyle:'short'});
 const localZone = Intl.DateTimeFormat().resolvedOptions().timeZone || 'enhedens tidszone';
 const fmt = epoch => cphDate.format(new Date(Number(epoch) * 1000));
 const toLocalInput = epoch => {
  const d=new Date(epoch*1000), pad=n=>String(n).padStart(2,'0');
  return `${d.getFullYear()}-${pad(d.getMonth()+1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
 };
 const btn=(label,action,style='')=>`<button class="btn ${style}" type="button" data-training="${action}">${esc(label)}</button>`;
 const labels={scheduled:'Planlagt',cancelled:'Aflyst',completed:'Afsluttet'};
 function item(row,archived){
  const closed=row.status!=='scheduled';
  const date=new Date(row.scheduledAt*1000);
  return `<article class="card training-card">
   <div class="training-card-head">
    <div><h3>${esc(row.title)}</h3><time datetime="${date.toISOString()}">${esc(fmt(row.scheduledAt))} · dansk tid</time></div>
    <div class="training-badges">${pill(!closed&&archived?'Afventer afslutning':labels[row.status]||'Planlagt',closed?'':'blue')}${row.personal?pill('Personlig tid'):''}</div>
   </div>
   <div class="training-meta"><span>${icon('location-dot')} ${esc(row.location)}</span><span>${icon('chalkboard-user')} ${esc(row.trainer)}</span>${row.targetName?`<span>${icon('user-graduate')} ${esc(row.targetName)}</span>`:''}</div>
   ${row.details?`<p class="training-details">${esc(row.details)}</p>`:''}
   ${row.canEdit&&!closed?`<div class="actions training-actions" data-training-id="${row.id}">
    ${archived?btn('Markér afsluttet','complete','primary') : btn('Redigér','edit')}
    ${btn('Aflys','cancel')}
   </div>`:''}
  </article>`;
 }
 function planner(row,students){
  const editing=Boolean(row?.id);
  const fields=Array.isArray(students)?students.slice():[];
  if(row?.targetId&&!fields.some(p=>p.id===row.targetId)) fields.push({id:row.targetId,name:row.targetName||'Tildelt elev'});
  return `<section class="card training-card training-planner"><h3>${editing?'Redigér træning':'Planlæg træning'}</h3>
   <form class="form-grid" data-training-form>
    <label class="full">Titel<input name="title" maxlength="120" value="${esc(row?.title||'')}" required></label>
    <label>Starttid<input name="scheduledAt" type="datetime-local" value="${row?.scheduledAt?toLocalInput(row.scheduledAt):''}" required><small>Indtast i enhedens tidszone: ${esc(localZone)}. Oversigten vises i dansk tid.</small></label>
    <label>Mødested<input name="location" value="${esc(row?.location||'')}" maxlength="160" required></label>
    <label class="full">Hvem er det for?<select name="targetId"><option value="">Alle elever</option>${fields.map(p=>`<option value="${esc(p.id)}"${p.id===row?.targetId?' selected':''}>${esc(p.name)} · ${esc(p.id)}</option>`).join('')}</select>
    <small>En personlig tid vises kun til eleven og trænerne. Opslag til alle kan også blive sendt til Discord, hvis webhook er slået til.</small></label>
    <label class="full">Note til deltagerne<textarea rows="4" name="details" maxlength="2500">${esc(row?.details||'')}</textarea></label>
    <div class="actions full">${btn('Tilbage','dismiss')}<button type="submit" class="btn primary">${editing?'Gem ændringer':'Udgiv træningsopslag'}</button></div>
   </form>
  </section>`;
 }
 function valid(m){return m.active&&m.root.isConnected&&mounts.get(m.root)===m}
 function render(m){
  if(!valid(m)) return;
  const {root,data,archived,page,editing,confirm,error,loading}=m;
  root.innerHTML=`<section class="training-board" aria-label="Politiskolens træningsplan">
   <div class="training-header"><div><p class="training-kicker">POLITISKOLE · FOR ELEVER OG TRÆNERE</p><h2>Træningsplan</h2><p class="muted">Dine tider og fælles træningsopslag.</p></div>
    ${data?.canManage?btn('Planlæg træning','create','primary'):''}</div>
   <div class="actions training-toolbar">
    ${btn('Kommende','upcoming',archived?'':'primary')}${btn('Arkiv','archive',archived?'primary':'')}${btn('Opdatér','refresh')}
   </div>
   ${error?`<p role="alert" class="training-error">${esc(error)}</p>`:''}
   ${editing?planner(editing.row,editing.students):''}
   ${confirm?`<section class="card training-card" role="group" aria-label="Bekræft valg"><strong>${confirm.status==='cancelled'?'Aflys':'Afslut'} ${esc(confirm.row.title)}?</strong><div class="actions training-actions">${btn('Fortryd','dismiss')}${btn(confirm.status==='cancelled'?'Ja, aflys':'Ja, afslut','confirm','primary')}</div></section>`:''}
   <div class="training-list" aria-live="polite">${loading?'<p role="status">Henter træningsplan …</p>':data?.items?.length?data.items.map(a=>item(a,archived)).join(''):`<div class="training-empty">${icon('calendar-day')}<strong>${archived?'Ingen træninger i arkivet.':'Du har ingen træningstider endnu.'}</strong><p>${archived?'Afsluttede, aflyste og tidligere tider vises her.':'Vent på, at en træner planlægger en tid. Du skal ikke ansøge igen som elev.'}</p></div>`}</div>
   ${!loading&&(page||data?.hasMore)?`<div class="actions training-actions">${page?btn('Forrige','previous'):''}${data?.hasMore?btn('Næste','next'):''}</div>`:''}
  </section>`;
 }
 async function refresh(m){
  m.loading=true; render(m);
  try{
   const data=await api('schoolTrainingList',{archived:m.archived,page:m.page});
   if(!valid(m))return;
   if(m.page>0&&!data.items?.length){m.page--;return refresh(m)}
   m.data=data;
  }catch(_){if(valid(m))m.error='Træningsplanen kunne ikke hentes. Tryk Opdatér for at prøve igen.'}
  finally{m.loading=false;render(m)}
 }
 async function run(m,fn){
  if(m.busy||!valid(m))return;
  m.busy=true;m.error='';
  try{await fn()}
  catch(_){if(valid(m))m.error='Ændringen kunne ikke gennemføres. Kontrollér oplysningerne, eller opdatér planen.'}
  finally{m.busy=false;render(m)}
 }
 function mount(root){
  if(!root)return;
  const previous=mounts.get(root);if(previous)previous.destroy();
  const m={root,active:true,page:0,archived:false,loading:true};
  mounts.set(root,m);
  const click=e=>{
   const b=e.target.closest('[data-training]');if(!b||!root.contains(b))return;
   const action=b.dataset.training;
   const row=Array.isArray(m.data?.items)?m.data.items.find(a=>a.id===Number(b.closest('[data-training-id]')?.dataset.trainingId)):undefined;
   run(m,async()=>{
    if(['upcoming','archive','previous','next','refresh'].includes(action)){
     m.editing=m.confirm=null;
     if(action==='upcoming'||action==='archive'){m.archived=action==='archive';m.page=0}
     if(action==='previous')m.page=Math.max(0,m.page-1);
     if(action==='next')m.page++;
     return refresh(m);
    }
    if(action==='dismiss'){m.editing=m.confirm=null;return}
    if(action==='create'||action==='edit'&&row?.canEdit){
     m.confirm=null;
     const students=await api('schoolTrainingStudents');
     if(valid(m))m.editing={row:action==='edit'?row:null,students};
     return;
    }
    if(['cancel','complete'].includes(action)&&row?.canEdit){
     m.editing=null;m.confirm={row,status:action==='cancel'?'cancelled':'completed'};return;
    }
    if(action==='confirm'&&m.confirm){
     const {row:target,status}=m.confirm;
     await api('schoolTrainingStatus',{id:target.id,revision:target.revision,status});
     if(!valid(m))return;
     m.confirm=null;toast(status==='cancelled'?'Træningen er aflyst.':'Træningen er afsluttet.');
     return refresh(m);
    }
   });
  };
  const submit=e=>{
   if(!e.target.matches('[data-training-form]'))return;
   e.preventDefault();
   const form=new FormData(e.target);
   const fields=Object.fromEntries(form);
   if(m.busy||!m.editing)return;
   // Reject nonexistent local times during the daylight-saving transition.
   const epoch=Math.floor(new Date(fields.scheduledAt).getTime()/1000);
   if(!Number.isFinite(epoch)||toLocalInput(epoch)!==fields.scheduledAt){toast('Vælg en gyldig dato og tid.',true);return}
   const send={...fields,scheduledAt:epoch};
   if(m.editing.row?.id){send.id=m.editing.row.id;send.revision=m.editing.row.revision}
   const before=m.editing.row;
   if(e.submitter)e.submitter.disabled=true;
   run(m,async()=>{
    // Keep typed values if the save fails.
    m.editing.row={...before,title:send.title,details:send.details,location:send.location,scheduledAt:epoch,targetId:send.targetId};
    try{await api('schoolTrainingSave',send)}catch(err){m.editing.row={...m.editing.row,id:before?.id,revision:before?.revision};throw err}
    if(!valid(m))return;
    m.editing=null;m.archived=false;m.page=0;toast('Træningsopslaget er gemt.');
    return refresh(m);
   });
  };
  root.addEventListener('click',click);root.addEventListener('submit',submit);
  m.destroy=()=>{m.active=false;root.removeEventListener('click',click);root.removeEventListener('submit',submit);mounts.delete(root)};
  refresh(m);
  return m.destroy;
 }
 window.PoliceTrainingUI={mount};
})();
