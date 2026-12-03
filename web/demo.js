'use strict';
// Browser demo only. The FiveM NUI always uses the server.
if(typeof GetParentResourceName!=='function'){
 const modules=[
  {id:'theory',label:'Teori og procedurer',required:true},
  {id:'radio',label:'Radio og dispatch',required:true},
  {id:'driving',label:'Kørsel og færdselskontrol',required:true},
  {id:'patrol',label:'Vejledt patrulje',required:true}
 ];
 const stamp=1791894600;
 const model={id:'demo:elev',name:'Maja Holm',revision:3,total:4,done:2,ready:false,
  exam:{status:'pending',attempts:0},certificate:false,progress:{
   theory:{passed:true,note:'Godkendt efter gennemgang af procedurer.',trainer:'Emil Madsen',at:stamp},
   radio:{passed:true,note:'Kort og tydelig radiomelding.',trainer:'Emil Madsen',at:stamp},
   driving:{passed:false,note:'Vi tager en tur mere med fokus på kryds.',trainer:'Emil Madsen',at:stamp}
  }};
 const mc={title:'MC-certifikat',subtitle:'Motorcykelenheden',body:'{navn} har gennemført MC-uddannelsen og er godkendt til patrulje på motorcykel.',theme:'gold',badge:'motorcycle'};
 const award={id:24,template_id:1,holder_id:'demo:emil',holder_name:'Emil Hansen',issuer_name:'Uddannelsesafdelingen',issued_epoch:stamp,expires_epoch:0,revoked_epoch:0,design:mc};
 window.PoliceDemo={
  response(action,d={}){
   switch(action){
    case 'schoolSelf':return {student:true,name:model.name,rank:'Politielev'};
    case 'schoolEducationSelf':return {student:true,card:model,modules,canManage:false};
    case 'certList':return {awards:!d.person||d.person==='demo:emil'?[award]:[],legacy:[],catalog:[{id:1,title:mc.title}],templates:[],canIssue:false,canEdit:false};
    case 'certPeople':return [{id:'demo:emil',name:'Emil Hansen'}];
    case 'certSearch':return !d.query||'emil hansen mc-certifikat'.includes(String(d.query).toLowerCase())?[award]:[];
   }
  }
 };
}
