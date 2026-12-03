'use strict';
(() => {
 const themes={navy:'Marineblå / sølv',gold:'Sort / guld',emerald:'Smaragd / messing',platinum:'Platin / isblå'};
 const badges={shield:['shield-halved','Politiskjold'],motorcycle:['motorcycle','Motorcykel'],star:['star','Stjerne'],graduation:['graduation-cap','Uddannelse']};
 const samples={
  mc:{title:'MC-certifikat',subtitle:'Motorcykelenheden · Operativ godkendelse',body:'Dette dokument bekræfter, at {navn} har gennemført politiets MC-uddannelse og er godkendt til patrulje på motorcykel.',theme:'gold',badge:'motorcycle',validity_days:0},
  academy:{title:'Politiskole gennemført',subtitle:'Politiets uddannelsesafdeling',body:'{navn} har gennemført politiskolens uddannelsesforløb og bestået de krævede moduler.',theme:'navy',badge:'graduation',validity_days:0},
  response:{title:'Udrykningscertifikat',subtitle:'Operativ kørsel · Kompetencebevis',body:'{navn} har bestået praktisk og teoretisk vurdering i udrykningskørsel.',theme:'emerald',badge:'shield',validity_days:90},
  blank:{title:'',subtitle:'',body:'',theme:'platinum',badge:'star',validity_days:0}
 };
 let epoch=0,data=null,person=null,searchRows=[],searchPeople=[];
 const node=()=>document.querySelector('[data-certificates-module]');
 const time=(v)=>Number(v)>0?new Date(Number(v)*1000).toLocaleDateString('da-DK',{day:'numeric',month:'short',year:'numeric'}):'Uden udløb';
 const serial=(id)=>id?'MDT-'+String(id).padStart(6,'0'):'FORHÅNDSVISNING';
 const status=(r)=>Number(r.revoked_epoch)>0?['Tilbagekaldt','red']:Number(r.expires_epoch)>0&&Number(r.expires_epoch)*1000<=Date.now()?['Udløbet','amber']:['Gyldigt','green'];
 const act=(label,action,attrs='',cls='')=>`<button type="button" class="btn ${cls}" data-cert-action="${action}" ${attrs}>${esc(label)}</button>`;
 const idAttr=(id)=>`data-cert-id="${esc(id)}"`;
 const iconName=(b)=>badges[b]?.[0]||badges.shield[0];
 function interpolate(str,r){
  const values={navn:r.holder_name||'Betjent Eksempel',udsteder:r.issuer_name||'Uddannelsesafdelingen',dato:r.issued_epoch?time(r.issued_epoch):'1. december',udløb:time(r.expires_epoch)};
  return String(str??'').replace(/\{(navn|udsteder|dato|udløb)\}/g,(_,key)=>values[key]);
 }
 function tile(r,preview=false){
  const d=r.design||{};
  const theme=Object.hasOwn(themes,d.theme)?d.theme:'navy', badge=iconName(d.badge);
  return `<article class="cert-tile cert-theme-${theme}" aria-label="${esc(d.title||'Certifikat')}" style="--cert-fade:${preview?0.035:0.06}">
   <div class="cert-holo">${icon(badge)}</div><div class="cert-eyebrow"><span>POLITIETS KOMPETENCEBEVIS</span><span>${esc(serial(r.id))}</span></div>
   <div class="cert-seal">${icon(badge)}</div><p class="cert-subtitle">${esc(d.subtitle||'Uddannelse og certificering')}</p>
   <h3>${esc(d.title||'Certifikatets titel')}</h3><div class="cert-holder">${esc(r.holder_name||'Betjent Eksempel')}</div>
   <p class="cert-body">${esc(interpolate(d.body||'Den valgte skabelons tekst vises her.',r))}</p>
   <div class="cert-foot"><div><small>UDSTEDET AF</small><span>${esc(r.issuer_name||'Uddannelsesafdelingen')}</span></div><div><small>UDSTEDT</small><span>${esc(r.issued_epoch?time(r.issued_epoch):'Eksempel')}</span></div><div><small>GYLDIG TIL</small><span>${esc(time(r.expires_epoch))}</span></div></div>
  </article>`;
 }
 function renderedAward(r){
  const s=status(r);return `<section class="cert-award">${tile(r)}
   <div class="cert-award-actions">${pill(...s)}${r.note?`<span>${esc(r.note)}</span>`:''}${r.revoke_reason?`<span>Grund: ${esc(r.revoke_reason)}</span>`:''}
   ${data?.canIssue&&!Number(r.revoked_epoch)?act('Tilbagekald','revoke',idAttr(r.id),'danger'):''}</div></section>`;
 }
 function markup(){
  const mine=person?person.name||person.id:'Mine certifikater';
  return `<div data-certificates-module class="cert-module">
   ${heading(person?'Certifikater · '+mine:mine, person?'Karakterens kompetencebeviser og tidligere udstedelser':'Se dine certifikater, og find betjente med en bestemt godkendelse.',`<div class="actions">${data.canIssue&&data.catalog?.length?act('Udsted certifikat','issue','','primary'):''}${data.canEdit?act('Ny skabelon','templateNew'):''}</div>`)}
   <div class="cert-awards">${(data.awards||[]).map(renderedAward).join('')||empty('Der er endnu ikke udstedt nye certifikater her.','certificate')}</div>
   ${data.legacy?.length?`<section class="card cert-panel"><h2>Tidligere certifikater</h2><p class="muted">Vises som historiske poster og tæller ikke som krav i nye ansøgninger.</p>
   ${data.legacy.map(c=>`<p><strong>${esc(c.title)}</strong> · ${esc(c.issuer||'Ledelsen')}${c.expires?' · '+esc(c.expires):''}<br>${esc(c.body||'')}</p>`).join('')}</section>`:''}
   ${!person?`<section class="card cert-panel"><h2>Find certifikater</h2><p class="muted">Søg på navn, karakter-id eller fx MC. Kun gyldige certifikater vises i søgningen.</p>
   <form data-cert-form="search" class="form-grid">${field('query','Navn, id eller certifikat')}${select('template','Certifikatfilter',[['','Alle typer'],...(data.catalog||[]).map(t=>[t.id,t.title])],'')}<div class="full"><button type="submit" class="btn primary">Søg</button></div></form><div data-cert-results aria-live="polite"></div></section>`:''}
   ${data.canEdit&&!person?`<section class="card cert-panel"><h2>Certifikatskabeloner</h2><p class="muted">Rediger design og tekst uden at ændre allerede udstedte certifikater.</p>${(data.templates||[]).map(t=>`<div class="cert-template-line">
   <span><strong>${esc(t.title)}</strong><small>${Number(t.active)===1||t.active===true?'Aktiv':'Arkiveret'} · ${esc(themes[t.theme]||'Marineblå / sølv')}</small></span><div class="actions">${act('Rediger','templateEdit',idAttr(t.id))}${act(Number(t.active)===1||t.active===true?'Arkivér':'Genaktivér','templateState',idAttr(t.id))}</div></div>`).join('')||empty('Vælg Ny skabelon for at komme i gang.','certificate')}</section>`:''}
   </div>`;
 }
 async function render(target){
  const version=++epoch;
  const next=await api('certList',target?.id?{person:target.id}:{});
  if(version!==epoch)return '';
  data=next;person=target||null;searchRows=[];searchPeople=[];
  return markup();
 }
 async function reload(){
  const current=node();if(!current)return;
  const html=await render(person);
  if(current.isConnected&&html)current.outerHTML=html;
 }
 function templateDialog(t){
  const m=t||samples.mc;
  modal(t?'Rediger certifikatskabelon':'Ny certifikatskabelon',`
   ${!t?select('starter','Startdesign',[['mc','MC'],['academy','Politiskole'],['response','Udrykning'],['blank','Tom skabelon']],'mc'):''}
   ${field('title','Titel',m.title,'text',true)}${field('subtitle','Undertitel',m.subtitle,'text',true)}${area('body','Certifikattekst',m.body)}
   <p class="muted full cert-tokens">Indsæt fx {navn}, {udsteder}, {dato} eller {udløb}. Disse udfyldes ved udstedelse.</p>
   ${select('theme','Farver',Object.entries(themes),m.theme)}${select('badge','Emblem',Object.entries(badges).map(([k,v])=>[k,v[1]]),m.badge)}
   ${field('validity_days','Gyldighed i dage · 0 = aldrig',m.validity_days,'number')}
   <div id="cert-template-preview" class="full"></div>${formButtons('Gem skabelon')}`,
   async d=>{await api('certTemplateSave',{...d,id:t?.id,revision:t?.revision});await reload();toast('Skabelonen er gemt.')},true);
  const form=document.querySelector('#modal-form');
  const paint=()=>{const preview=document.querySelector('#cert-template-preview');if(preview)preview.innerHTML=tile({design:Object.fromEntries(new FormData(form))},true)};
  form.addEventListener('input',paint);
  form.addEventListener('change',e=>{
   if(e.target.name==='starter'){
    const sample=samples[e.target.value];
    if(sample)for(const [k,v] of Object.entries(sample))if(form.elements.namedItem(k))form.elements.namedItem(k).value=v;
   }
   paint();
  });
  paint();
 }
 function issueDialog(){
  const list=data.catalog||[];if(!list.length)return;
  modal('Udsted certifikat',select('template','Skabelon',list.map(t=>[t.id,t.title]),list[0].id)+
   field('holder','Modtager · præcist karakter-id',person?.id||'','text',true)+
   area('note','Bemærkning (valgfri)')+formButtons('Udsted'),async d=>{
    await api('certIssue',d);await reload();toast('Certifikatet er udstedt.')
   });
 }
 function resultList(){
  const container=node()?.querySelector('[data-cert-results]');if(!container)return;
  const found=searchRows.map((r,i)=>`<div class="cert-template-line"><span><strong>${esc(r.holder_name)}</strong><small>${esc(r.design?.title||'Certifikat')} · ${esc(r.holder_id)}</small></span><div class="actions">${act('Vis certifikat','result',`data-cert-index="${i}"`)}</div></div>`).join('');
  const people=searchPeople.map((p,i)=>`<div class="cert-template-line"><span><strong>${esc(p.name)}</strong><small>${esc(p.id)}</small></span>${act('Alle certifikater','person',`data-cert-index="${i}"`)}</div>`).join('');
  container.innerHTML=(found?'<h3>Gyldige certifikater</h3>'+found:'')+(people?'<h3>Karakterer</h3>'+people:'')||empty('Ingen karakterer eller gyldige certifikater matchede.','magnifying-glass');
 }
 document.addEventListener('submit',e=>{
  if(e.target.dataset?.certForm!=='search')return;
  e.preventDefault();
  const el=node(), v=epoch, form=Object.fromEntries(new FormData(e.target));
  safe(async()=>{
   const [rows,people]=await Promise.all([api('certSearch',form),form.query?.trim().length>=2&&!form.template?api('certPeople',{query:form.query}):[]]);
   if(v===epoch&&node()===el){searchRows=rows||[];searchPeople=people||[];resultList()}
  });
 });
 document.addEventListener('click',e=>{
  const b=e.target.closest?.('[data-cert-action]');if(!b||!b.closest('[data-certificates-module]'))return;
  const action=b.dataset.certAction,id=b.dataset.certId;
  if(action==='templateNew'){templateDialog();return}
  if(action==='issue'){issueDialog();return}
  const currentTemplate=(data?.templates||[]).find(t=>String(t.id)===id);
  if(action==='templateEdit'&&currentTemplate){templateDialog(currentTemplate);return}
  if(action==='templateState'&&currentTemplate){
   const active=!(Number(currentTemplate.active)===1||currentTemplate.active===true), label=active?'Genaktivér':'Arkivér';
   modal(label+' skabelon',`<p class="full">Dette ændrer ikke allerede udstedte certifikater.</p>`+formButtons(label),async()=>{
    await api('certTemplateState',{id:currentTemplate.id,revision:currentTemplate.revision,active});await reload();toast('Skabelonen er opdateret.')
   });return;
  }
  if(action==='revoke'){
   modal('Tilbagekald certifikat',area('reason','Grund (påkrævet)')+formButtons('Tilbagekald'),async d=>{
    await api('certRevoke',{id,reason:d.reason});await reload();toast('Certifikatet er tilbagekaldt.')
   });return;
  }
  if(action==='person'){
   const p=searchPeople[Number(b.dataset.certIndex)];if(p)openTab('certificates',{key:'cert:'+p.id,title:'Certifikater',certPerson:p});return;
  }
  if(action==='result'){
   const r=searchRows[Number(b.dataset.certIndex)];if(r)modal(r.design?.title||'Certifikat',`<div class="full">${tile(r)}</div>`,null,true);
  }
 });
 window.PoliceCertificateUI={render};
})();
