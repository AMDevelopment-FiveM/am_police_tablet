'use strict';
(() => {
 const mounts=new WeakMap();
 const count=v=>Number(v)||0;
 const moment=v=>count(v)?date(count(v)*1000):'';
 const btn=(name,action,value='',cls='')=>`<button type="button" class="btn ${cls}" data-edu="${action}" data-value="${esc(value)}">${esc(name)}</button>`;
 const block=(title,body)=>`<section class="card edu-card"><h2>${esc(title)}</h2>${body}</section>`;
 const area=(note='',max=650)=>`<label class="full">Note til eleven<textarea name="note" rows="3" maxlength="${max}">${esc(note)}</textarea></label>`;
 const textBlock=v=>`<span class="edu-note">${esc(v||'')}</span>`;
 const valid=m=>m.active&&mounts.get(m.root)===m&&m.root.isConnected;
 const labels={passed:'Bestået',failed:'Ikke bestået',pending:'Under uddannelse'};
 function status(card){return card.exam.status==='passed'?'Bestået':card.ready?'Klar til eksamen':'Under uddannelse'}
 function modules(card,definitions,edit){
  return (definitions||[]).map(d=>{
   const progress=card.progress?.[d.id];
   const state=progress?.passed?'Godkendt':progress?'Skal øves igen':'Afventer';
   return `<article class="edu-module"><div class="edu-module-head"><strong>${esc(d.label)}</strong><span>${pill(state,progress?.passed?'green':'amber')} ${d.required?pill('Obligatorisk'):pill('Valgfrit')}</span></div>
    ${progress?.note?`<p>${textBlock(progress.note)}</p>`:''}
    ${progress?.trainer?`<small>${esc(progress.trainer)} · ${esc(moment(progress.at))}</small>`:''}
    ${edit?`<form class="form-grid edu-module-form" data-edu-form="module" data-module-id="${esc(d.id)}">${area(progress?.note)}
    <div class="actions full"><button type="submit" class="btn primary" value="pass">Godkend modul</button>
    <button type="submit" class="btn" value="practice">Markér til mere øvelse</button></div></form>`:''}</article>`;
  }).join('')||empty('Der er endnu ingen konfigurerede moduler.');
 }
 function certificate(card){
  const c=card.certificate;
  if(!c)return '';
  const expired=count(c.expires)>0&&count(c.expires)*1000<=Date.now();
  return `<div class="edu-certificate"><span>${icon('award')}</span><div><small>UDDANNELSESBEVIS · #${esc(c.id)}</small><h3>${esc(c.title||'Politiskolen – Bestået')}</h3>
    <p>Udstedt ${esc(moment(c.issued))} ${count(c.revoked)?pill('Tilbagekaldt','amber'):expired?pill('Udløbet','amber'):pill('Gyldigt','green')}</p></div></div>`;
 }
 function cardView(card,definitions,edit,detail=false){
  if(!card)return empty('Du har ikke et uddannelseskort endnu.','graduation-cap');
  const passed=card.exam.status==='passed',mayWrite=edit&&!passed;
  const percent=card.total?Math.round(card.done*100/card.total):0;
  return `<div class="edu-headline"><div><small>${detail?'ELEVENS KORT':'MIT UDDANNELSESKORT'}</small><h2>${esc(card.name)}</h2><p>${esc(status(card))}</p></div>
    <div class="edu-meter"><strong>${esc(card.done)} / ${esc(card.total)}</strong><small>obligatoriske moduler</small><progress max="100" value="${percent}">${percent}%</progress></div></div>`+
   (detail&&!edit&&!passed?'<p class="edu-hint">Eleven skal være online med den korrekte elevrang for at ændre kortet.</p>':'')+
   block('Moduler',modules(card,definitions,mayWrite))+
   block('Afsluttende prøve',`<p>${pill(labels[card.exam.status]||'Afventer',passed?'green':'blue')}${card.ready&&!passed?' Alle obligatoriske moduler er godkendt.':!passed?' Godkend alle obligatoriske moduler før eksamen.':''}</p>
   ${count(card.exam.attempts)?`<p><small>Forsøg: ${esc(card.exam.attempts)} · Senest: ${esc(moment(card.exam.at))} · ${esc(card.exam.trainer||'')}</small></p>`:''}
   ${card.exam.note?`<p>${textBlock(card.exam.note)}</p>`:''}
   ${mayWrite&&card.ready?`<form class="form-grid" data-edu-form="exam">${area('',900)}
   <div class="actions full"><button type="submit" class="btn primary" value="passed">Registrér bestået og udsted bevis</button>
   <button type="submit" class="btn" value="failed">Registrér ikke bestået</button></div></form>`:''}${certificate(card)}`);
 }
 function render(m){
  if(!valid(m)||!m.self)return;
  m.root.innerHTML=`<header class="edu-intro"><div><small>RIGSPOLITIET · POLITISKOLE</small><h1>Uddannelseskort</h1></div>
   <div class="actions">${btn('Mit kort','self','',m.view==='self'?'primary':'')}${m.self.canManage?btn('Elevoversigt','list','',m.view!=='self'?'primary':''):''}${btn('Opdatér','refresh')}</div></header>`+
   (m.view==='list'?block('Elever',`<label>Søg i elevoversigten<input data-edu-filter placeholder="Navn eller karakter-id"></label><div data-edu-rows>${listRows(m,'')}</div>`):
    m.view==='student'&&m.detail?btn('Tilbage til elever','list')+cardView(m.detail.card,m.detail.modules,m.detail.online,true):
    cardView(m.self.card,m.self.modules,false));
 }
 function listRows(m,q){
  const needle=String(q).trim().toLocaleLowerCase('da-DK');
  return m.roster.filter(r=>(r.name+' '+r.id).toLocaleLowerCase('da-DK').includes(needle)).map(r=>`<div class="edu-roster"><div><strong>${esc(r.name)}</strong><small>${r.online?'Online':'Offline'} · ${esc(labels[r.status]||'Afventer')}</small></div>${btn('Åbn kort','student',r.id)}</div>`).join('')||empty('Ingen elever matcher søgningen.','graduation-cap');
 }
 async function request(m,action,data){
  const response=await api(action,data);
  if(!valid(m))throw new Error('View changed');
  return response;
 }
 async function loadView(m){
  m.self=await request(m,'schoolEducationSelf');
  if(m.view!=='self'&&!m.self.canManage){m.view='self';m.detail=null;m.roster=[]}
  if(m.view==='list'){
   const roster=await request(m,'schoolEducationList');
   m.roster=Array.isArray(roster)?roster:[];
  }else if(m.view==='student')m.detail=await request(m,'schoolEducationStudent',{id:m.student});
  render(m);
 }
 async function work(m,el,fn){
  if(m.busy)return;m.busy=true;if(el)el.disabled=true;
  try{await fn()}catch(_){}finally{m.busy=false;if(el)el.disabled=false}
 }
 function mount(root){
  const m={root,active:true,view:'self',roster:[],busy:false};
  mounts.set(root,m);root.innerHTML='<p>Henter uddannelseskort…</p>';
  root.onclick=e=>{
   const b=e.target.closest('[data-edu]');if(!b)return;
   work(m,b,async()=>{
    const action=b.dataset.edu;
    if(action==='student'){m.student=b.dataset.value;m.view='student'}
    if(action==='self'||action==='list')m.view=action;
    await loadView(m);
   });
  };
  root.oninput=e=>{
   if(e.target.matches('[data-edu-filter]')){
    const list=root.querySelector('[data-edu-rows]');
    if(list)list.innerHTML=listRows(m,e.target.value);
   }
  };
  root.onsubmit=e=>{
   e.preventDefault();const f=e.target,b=e.submitter;
   if(!m.detail?.card||!b)return;
   const note=String(new FormData(f).get('note')||'');
   work(m,b,async()=>{
    const common={id:m.detail.card.id,revision:m.detail.card.revision,note};
    if(f.dataset.eduForm==='module'){
     await request(m,'schoolEducationModule',{...common,module:f.dataset.moduleId,passed:b.value==='pass'});
     toast('Modulet er opdateret.');
    }else if(f.dataset.eduForm==='exam'){
     if(b.value==='failed'&&!note.trim()){toast('Skriv kort, hvad eleven skal arbejde videre med.',true);return}
     if(b.value==='passed'&&b.dataset.confirm!=='true'){
      b.dataset.confirm='true';b.textContent='Bekræft bestået og udsted';return;
     }
     await request(m,'schoolEducationExam',{...common,result:b.value});
     toast(b.value==='passed'?'Bestået · skolecertifikatet er udstedt.':'Eksamensforsøget er gemt.');
    }
    await loadView(m);
   });
  };
  work(m,null,()=>loadView(m));
  return ()=>{m.active=false;root.onclick=root.oninput=root.onsubmit=null;mounts.delete(root)};
 }
 window.PoliceEducationUI={mount};
})();
