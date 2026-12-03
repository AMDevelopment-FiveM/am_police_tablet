'use strict';
(() => {
 let host,model,view='board',detail,queue,target,archive=false,page=0,busy=false,epoch=0;
 const array=v=>Array.isArray(v)?v:[];
 const normalize=m=>({...m,items:array(m.items),mine:array(m.mine),roles:array(m.roles),certificates:array(m.certificates)});
 const nameOf=(items,id)=>array(items).find(x=>String(x.id)===String(id))?.title||String(id);
 const status={pending:'Afventer svar',approved:'Godkendt',rejected:'Afvist'};
 const wrap=(h,body)=>`<section class="card career-block"><h2>${esc(h)}</h2>${body}</section>`;
 const btn=(title,act,value='',cls='')=>`<button type="button" class="btn ${cls}" data-career="${act}" data-value="${esc(value)}">${esc(title)}</button>`;
 const formBtn=title=>`<button type="submit" class="btn primary">${esc(title)}</button>`;
 const note=(name,label,value='',req=false,max=2000)=>`<label class="full">${esc(label)}<textarea name="${name}" rows="4" maxlength="${max}" ${req?'required':''}>${esc(value)}</textarea></label>`;
 const options=(list,id='')=>list.map(x=>`<option value="${esc(x.id)}" ${String(x.id)===String(id)?'selected':''}>${esc(x.title)}</option>`).join('');
 const checks=(legend,name,list,values=[])=>`<fieldset class="career-picks full"><legend>${esc(legend)}</legend>${list.map(x=>`<label><input type="checkbox" name="${name}" value="${esc(x.id)}" ${array(values).map(String).includes(String(x.id))?'checked':''}> ${esc(x.title)}</label>`).join('')||'<span>Ingen tilgængelige endnu</span>'}</fieldset>`;
 const pretty=v=>`<span class="career-copy">${esc(v||'Ikke angivet')}</span>`;
 const mineLabels=()=>model.roles.filter(r=>model.ownRoles?.[r.id]).map(r=>pill(r.title,'blue')).join(' ');
 function board(){
  const mine=(model.mine||[]).map(r=>btn(status[r.status]+' · #'+r.id,'application',r.id)).join('');
  return wrap('Opslag',model.items.map(t=>`<div class="career-row"><div><strong>${esc(t.title)}</strong><small>${t.active?'Åbent':'Lukket'}</small></div>${btn('Åbn opslag','template',t.id)}</div>`).join('')||empty('Der er ingen aktive opslag.','clipboard'))+
   wrap('Mine ansøgninger',mine||empty('Du har ingen ansøgninger endnu.'))+
   wrap('Mine tabletroller',mineLabels()||'<p>Du har endnu ingen tabletroller.</p>');
 }
 function template(){
  const t=detail,f=t.form;
  const req=`<ul class="career-req">${f.job?`<li>Job: ${esc(f.job)}</li>`:''}${f.minGrade!=null?`<li>Mindste framework-rang: ${esc(f.minGrade)}</li>`:''}
    ${(f.eligible||[]).length?`<li>Mindst én af: ${esc(f.eligible.map(id=>nameOf(model.roles,id)).join(', '))}</li>`:''}
    ${(f.certificates||[]).length?`<li>Kræver: ${esc(f.certificates.map(id=>nameOf(model.certificates,id)).join(', '))}</li>`:''}</ul>`;
  return btn('Tilbage','board')+wrap(t.title,pretty(f.description)+req+
   (t.own?btn('Se min ansøgning · '+status[t.own.status],'application',t.own.id):
    t.available?`<form class="form-grid" data-career-form="submit">${(f.questions||[]).map((q,i)=>note('answer'+i,q.title,'',q.required)).join('')}<div class="full">${formBtn('Send ansøgning')}</div></form>`:
    `<p>${esc(t.reason||'Opslaget er lukket.')}</p>`)+
   (model.top?btn('Redigér opslag','edit',t.id):''));
 }
 const questionRow=(q={title:'',required:true})=>`<div class="career-question"><input name="question" aria-label="Spørgsmål" placeholder="Skriv et spørgsmål" maxlength="220" required value="${esc(q.title)}"><label><input name="required" type="checkbox" ${q.required?'checked':''}> Skal besvares</label>${btn('Fjern','removeQuestion')}</div>`;
 function editor(){
  const r=detail||{},f=r.form||{};
  return btn('Tilbage','board')+wrap(r.id?'Redigér ansøgningsopslag':'Nyt ansøgningsopslag',`<form class="form-grid" data-career-form="edit">
   <label class="full">Overskrift<input name="title" maxlength="150" required value="${esc(r.title||'')}"></label>
   ${note('description','Opslagstekst',f.description,false,2400)}
   <label>Framework-job (valgfrit)<input name="job" maxlength="60" placeholder="fx police" value="${esc(f.job||'')}"></label>
   <label>Mindste framework-rang (valgfrit)<input name="minGrade" type="number" min="0" max="100" step="1" value="${esc(f.minGrade??'')}"></label>
   ${checks('Tabletroller der må søge (mindst én; tomt = alle i skole/MDT)','eligible',model.roles,f.eligible)}
   ${checks('Tabletroller der må behandle (øverste rang kan altid se alle)','reviewers',model.roles,f.reviewers)}
   ${checks('Påkrævede certifikater (alle skal være gyldige)','certificates',model.certificates,f.certificates)}
   <label class="full">Giv tabletrolle ved godkendelse (valgfrit)<select name="award"><option value="">Ingen</option>${options(model.roles,f.award)}</select></label>
   <div class="full"><strong>Spørgsmål til ansøgeren</strong><div data-career-questions>${(f.questions||[{title:'',required:true}]).map(questionRow).join('')}</div>${btn('Tilføj spørgsmål','addQuestion')}</div>
   <div class="actions full"><label><input name="active" type="checkbox" ${r.active!==false?'checked':''}> Opslaget er åbent</label>${formBtn('Gem opslag')}</div>
   </form>`);
 }
 function reviewList(){
  const items=array(queue?.items);
  return `<div class="actions">${btn('Afventer','queue','',''+(!archive?'primary':''))}${btn('Afsluttede','archive','',archive?'primary':'')}</div>`+
   wrap(archive?'Afsluttede ansøgninger':'Ansøgninger til behandling',items.map(r=>`<div class="career-row"><div><strong>${esc(r.character_name)} · ${esc(r.title)}</strong><small>${esc(status[r.status]||r.status)}</small></div>${btn('Åbn','application',r.id)}</div>`).join('')||empty('Ingen ansøgninger her.'))+
   `<div class="actions">${page>0?btn('Forrige','previous'):''}${queue?.more?btn('Næste','next'):''}</div>`;
 }
 function application(){
  const a=detail,f=a.form;
  return btn('Tilbage',a.canReview?'backQueue':'board')+wrap(f.title,`<p>${esc(a.character)} · ${pill(status[a.status]||a.status,'blue')}</p>`+
   (f.answers||[]).map(x=>`<p><strong>${esc(x.question)}</strong><br>${pretty(x.answer)}</p>`).join('')+
   (a.granted?`<p>Tabletrolle: ${esc(nameOf(model.roles,a.granted))}</p>`:'')+
   (f.decision?`<p><strong>Besked</strong><br>${pretty(f.decision)}</p>`:'')+
   (a.canReview&&a.status==='pending'?`<form class="form-grid" data-career-form="review">${note('note','Besked til ansøgeren',f.decision,false,1500)}
    <div class="actions full"><button type="submit" class="btn primary" value="approved">Godkend</button><button type="submit" class="btn danger" value="rejected">Afvis</button></div></form>`:''));
 }
 function roles(){
  return wrap('Tabletroller',`<p>Rollerne gælder kun i tabletten. De ændrer ikke framework-job eller rang.</p><div class="career-role-list">${model.roles.map(r=>pill(r.title)).join(' ')}</div>
   <form class="form-grid" data-career-form="roleCreate"><label>Rollenavn<input name="title" required maxlength="120" placeholder="fx MC-instruktør"></label>
   <label>Internt id (valgfrit)<input name="id" maxlength="64" pattern="custom_[a-z0-9_]+" placeholder="Laves automatisk"></label><div class="full">${formBtn('Gem tabletrolle')}</div></form>`)+
   wrap('Tildel til en karakter',`<form class="form-grid" data-career-form="roleTarget"><label>Præcist karakter-id<input required name="id" value="${esc(target?.id||'')}"></label><div class="full">${formBtn('Find person')}</div></form>`+
    (target?`<h3>${esc(target.name||target.id)}</h3><div class="career-role-list">${model.roles.filter(r=>target.roles[r.id]).map(r=>pill(r.title,'blue')).join(' ')||'Ingen roller'}</div>
    <form class="form-grid" data-career-form="roleGrant"><label>Tabletrolle<select name="role">${options(model.roles)}</select></label>
    <div class="actions full"><button type="submit" class="btn primary" value="grant">Tildel</button><button type="submit" class="btn danger" value="revoke">Fjern</button></div></form>`:''));
 }
 function render(){
  if(!host?.isConnected||!model)return;
  host.innerHTML=`<div class="career-intro"><small>RIGSPOLITIET · KARRIERE</small><h1>Ansøgninger og tabletroller</h1><p>Find opslag og følg dine ansøgninger.</p>
   <div class="actions">${btn('Opslag og mine ansøgninger','board')}${model.review?btn('Behandl ansøgninger','queue'):''}${model.top?btn('Nyt opslag','new')+btn('Administrér tabletroller','roles'):''}</div></div>`+
   ({board,template,editor,queue:reviewList,application,roles}[view]||board)();
 }
 async function request(action,data){
  const token=epoch;
  const result=await api(action,data);
  if(token!==epoch||!host?.isConnected) throw new Error('View changed');
  return result;
 }
 async function loadQueue(){queue=await request('schoolCareerQueue',{archive,page});view='queue';render()}
 async function go(action,value,element){
  switch(action){
   case 'addQuestion':{const q=host.querySelector('[data-career-questions]');if(q.children.length<10)q.insertAdjacentHTML('beforeend',questionRow());return}
   case 'removeQuestion':{const row=element.closest('.career-question');if(row.parentElement.children.length>1)row.remove();return}
   case 'board': model=normalize(await request('schoolCareerHome'));view='board';break;
   case 'template':detail=await request('schoolCareerTemplate',{id:value});view='template';break;
   case 'edit':view='editor';break;
   case 'new':detail=null;view='editor';break;
   case 'queue':case 'archive':archive=action==='archive';page=0;await loadQueue();return;
   case 'backQueue':await loadQueue();return;
   case 'next':page++;await loadQueue();return;
   case 'previous':page=Math.max(0,page-1);await loadQueue();return;
   case 'application':detail=await request('schoolCareerApplication',{id:value});view='application';break;
   case 'roles':target=null;view='roles';break;
  }
  render();
 }
 async function submit(form,button){
  const type=form.dataset.careerForm,f=new FormData(form);
  if(type==='edit'){
   const fields=Object.fromEntries(f);
   const payload={...fields,id:detail?.id,revision:detail?.revision,active:f.has('active'),
    eligible:f.getAll('eligible'),reviewers:f.getAll('reviewers'),certificates:f.getAll('certificates'),
    questions:[...form.querySelectorAll('.career-question')].map(q=>({title:q.querySelector('[name="question"]').value,required:q.querySelector('[name="required"]').checked}))};
   const saved=await request('schoolCareerSaveTemplate',payload);toast('Opslaget er gemt.');await go('template',saved.id);
  }else if(type==='submit'){
   await request('schoolCareerSubmit',{id:detail.id,revision:detail.revision,answers:(detail.form.questions||[]).map((_,i)=>f.get('answer'+i)||'')});
   toast('Ansøgningen er sendt.');await go('board');
  }else if(type==='review'){
   const id=detail.id;
   await request('schoolCareerReview',{id,revision:detail.revision,status:button.value,note:f.get('note')});toast('Afgørelsen er gemt.');await go('application',id);
  }else if(type==='roleCreate'){
   const entry=Object.fromEntries(f);
   if(!entry.id){
    const slug=entry.title.toLowerCase().replace(/æ/g,'ae').replace(/ø/g,'oe').replace(/å/g,'aa').normalize('NFD')
     .replace(/[̀-ͯ]/g,'').replace(/[^a-z0-9]+/g,'_').replace(/^_+|_+$/g,'').slice(0,55);
    if(!slug){toast('Vælg et internt id som custom_instruktor.',true);return}
    entry.id='custom_'+slug;
   }
   await request('schoolCareerRoleCreate',entry);model=normalize(await request('schoolCareerHome'));toast('Tabletrollen er gemt.');render();
  }else if(type==='roleTarget'){
   target=await request('schoolCareerRoleTarget',{id:f.get('id')});render();
  }else if(type==='roleGrant'){
   const id=target.id;
   await request('schoolCareerRoleGrant',{id,role:f.get('role'),allowed:button.value==='grant'});
   target=await request('schoolCareerRoleTarget',{id});model=normalize(await request('schoolCareerHome'));toast('Tabletrollen er opdateret.');render();
  }
 }
 async function run(element,fn){
  if(busy)return;busy=true;const token=epoch;if(element)element.disabled=true;
  try{await fn()}catch(_){}finally{if(token===epoch)busy=false;if(element)element.disabled=false}
 }
 window.PoliceCareerUI={
  async mount(el){
   host=el;view='board';detail=queue=target=null;archive=false;page=0;model=null;busy=false;++epoch;
   el.innerHTML='<p>Henter opslag…</p>';
   el.onclick=e=>{const b=e.target.closest('[data-career]');if(b)run(b,()=>go(b.dataset.career,b.dataset.value,b))};
   el.onsubmit=e=>{e.preventDefault();if(e.submitter)run(e.submitter,()=>submit(e.target,e.submitter))};
   try{model=normalize(await request('schoolCareerHome'));render()}catch(_){}
  },
  unmount(){++epoch;host=null;model=null;busy=false}
 };
})();
