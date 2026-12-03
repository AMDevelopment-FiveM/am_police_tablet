-- AM · MDT-serverkode
local ready = false
local sessions, limits, openLocks, units, lastAlerts, radioMembers = {}, {}, {}, {}, {}, {}
local resource = GetCurrentResourceName()
local function text(v,max) return tostring(v or ''):sub(1,max or 180) end
local function decode(v) local ok,d=pcall(json.decode,v or '{}'); return ok and type(d)=='table' and d or {} end
local function fail(msg) error({public=msg},0) end
local function requireText(v,max) local s=text(v,max); if not s:find('%S') then fail('Udfyld de påkrævede felter.') end; return s end
local function rate(src,key,count,seconds)
    local k=tostring(src)..':'..key; local now=os.time(); local r=limits[k]
    if not r or now>=r.reset then r={count=0,reset=now+seconds}; limits[k]=r end
    r.count=r.count+1; if r.count>count then fail('For mange forsøg. Prøv igen om lidt.') end
end
local function identity(src)
    local p=Bridge.player(src); local j=p and Config.Jobs[p.job]
    if not p or not j or PoliceSchool.isStudent(p) or (Config.RequireDuty and not p.duty) then fail('Du har ikke adgang til politi-tabletten.') end
    p.group=j.group; p.adminGrade=j.adminGrade; p.admin=IsPlayerAceAllowed(src,Config.AdminAce) or p.grade>=j.adminGrade
    return p
end
local function authorized(src)
    local p=identity(src); local s=sessions[src]
    if not s or s.id~=p.id or s.group~=p.group or s.job~=p.job then fail('Åbn politi-tabletten igen.') end
    p.profile=s.profile; return p
end
local function admin(p) if not p.admin then fail('Denne handling kræver ledelsesadgang.') end end
local function audit(p,action,target)
    MySQL.insert.await('INSERT INTO police_tablet_audit (group_name,actor,actor_name,action,target) VALUES (?,?,?,?,?)',{p.group,p.id,p.name,action,text(target)})
end
local function doc(row) if row then row.payload=decode(row.payload) end; return row end
local function document(p,id,kind)
    local r=doc(MySQL.single.await('SELECT * FROM police_tablet_documents WHERE id=? AND group_name=?',{tonumber(id) or 0,p.group}))
    if not r or (kind and r.kind~=kind) then fail('Posten findes ikke, eller du har ikke adgang.') end; return r
end
local function coords(src)
    local ped=GetPlayerPed(src); if not ped or ped==0 then fail('Spilleren er ikke klar.') end
    local c=GetEntityCoords(ped); return {x=c.x,y=c.y,z=c.z}
end
local function publicUnits(group)
    local out={}; for id,u in pairs(units) do if u.group==group then
        local copy={id=id,name=u.name,status=u.status,radio=u.radio,members={},coords=u.coords}
        for _,src in ipairs(u.members) do local ok,p=pcall(identity,src); if ok then copy.members[#copy.members+1]={source=src,name=p.name,id=p.id} end end
        if #copy.members>0 then out[#out+1]=copy end
    end end
    table.sort(out,function(a,b)return a.name<b.name end); return out
end
local function publicRadioMembers(group)
    local out={}
    for _,player in ipairs(GetPlayers()) do
        local src=tonumber(player); local ok,p=pcall(identity,src)
        if ok and p.group==group then
            local entry=radioMembers[src]; local channel=entry and entry.channel
            local voiceOk,voiceChannel=pcall(function() return tonumber(Player(src).state.radioChannel) end)
            if voiceOk and voiceChannel and voiceChannel>0 then channel=voiceChannel end
            if channel then
                local profile=sessions[src] and sessions[src].profile or {}
                out[#out+1]={source=src,id=p.id,name=p.name,channel=channel,callsign=profile.callsign or ''}
            end
        end
    end
    table.sort(out,function(a,b)return a.channel==b.channel and a.name<b.name or a.channel<b.channel end)
    return out
end
local function snapshot(p)
    local rows=MySQL.query.await('SELECT * FROM police_tablet_documents WHERE group_name=? ORDER BY updated_at DESC LIMIT 500',{p.group})
    local visible={}
    for _,r in ipairs(rows) do
        if r.kind~='application' or p.admin or r.author==p.id then doc(r); visible[#visible+1]=r end
    end
    return {documents=visible,units=publicUnits(p.group),radioMembers=publicRadioMembers(p.group)}
end
local function push(group)
    CreateThread(function()
        for src in pairs(sessions) do
            local ok,p=pcall(authorized,src)
            if ok and p.group==group then
                local state=snapshot(p)
                local valid,live=pcall(authorized,src)
                if valid and live.id==p.id and live.group==p.group and live.admin==p.admin then
                    TriggerClientEvent('police_tablet:sync',src,{documents=state.documents,units=state.units,radioMembers=state.radioMembers,me=live})
                end
            end
        end
    end)
end
local function removeMember(src)
    for id,u in pairs(units) do
        for i=#u.members,1,-1 do if u.members[i]==src then table.remove(u.members,i) end end
        if #u.members==0 then units[id]=nil end
    end
end
local function unitFor(src) for _,u in pairs(units) do for _,s in ipairs(u.members) do if s==src then return u end end end end
local function cameraList(p)
    local list={}; for _,c in ipairs(Config.Cameras) do local copy={}; for k,v in pairs(c) do copy[k]=v end; copy.online=true; list[#list+1]=copy end
    for _,r in ipairs(MySQL.query.await("SELECT * FROM police_tablet_documents WHERE kind='camera' AND group_name=? AND status<>'deleted'",{p.group})) do
        local c=decode(r.payload); c.id='custom:'..r.id; c.name=r.title; c.online=r.status~='offline'; list[#list+1]=c
    end
    return list
end
local function saveAlert(group,data,author)
    if not group or type(data)~='table' or type(data.coords)~='table' then return nil end
    local c=data.coords
    for _,k in ipairs({'x','y','z'}) do if type(c[k])~='number' or c[k]~=c[k] or math.abs(c[k])>20000 then return nil end end
    local body={coords=c,description=text(data.description,4000),location=text(data.location),priority=data.priority=='high' and 'high' or data.priority=='low' and 'low' or 'medium',radio=1,assigned={}}
    local id=MySQL.insert.await("INSERT INTO police_tablet_documents (kind,group_name,title,payload,author) VALUES ('alert',?,?,?,?)",{group,text(data.title or 'Ny hændelse'),json.encode(body),author or 'dispatch'})
    push(group)
    for src in pairs(sessions) do local ok,p=pcall(authorized,src); if ok and p.group==group then TriggerClientEvent('police_tablet:alert',src,{id=id,title=text(data.title or 'Ny hændelse'),priority=body.priority,coords=c,radio=body.radio}) end end
    return id
end
local handlers={}
handlers.bootstrap=function(src)
    rate(src,'mdt_open',10,20)
    if PoliceSchool.isStudent(Bridge.player(src)) then
        local d=handlers.schoolSelf(src)
        if not d.student then fail('Din elevrang har ændret sig.') end
        return {schoolOnly=d}
    end
    if openLocks[src] then fail('Tabletten åbner allerede.') end
    local token={}; openLocks[src]=token
    local ok,result=pcall(function()
        local p=identity(src)
        local old=sessions[src]
        if old and (old.id~=p.id or old.group~=p.group or old.job~=p.job) then
            sessions[src]=nil; removeMember(src); radioMembers[src]=nil
        end
        local account=MySQL.single.await('SELECT profile FROM police_tablet_accounts WHERE identifier=?',{p.id})
        if not account then
            MySQL.insert.await('INSERT IGNORE INTO police_tablet_accounts (identifier,password_hash,profile) VALUES (?,?,?)',{p.id,'!framework-auth',json.encode({callsign='',division='Patrulje',dispatcher=false})})
            account=MySQL.single.await('SELECT profile FROM police_tablet_accounts WHERE identifier=?',{p.id})
        end
        p.profile=decode(account and account.profile)
        local state=snapshot(p); local cameras=cameraList(p)
        local live=identity(src)
        if openLocks[src]~=token or live.id~=p.id or live.job~=p.job or live.group~=p.group or live.admin~=p.admin then fail('Din karakter eller dit job har ændret sig.') end
        live.profile=p.profile
        sessions[src]={id=live.id,group=live.group,job=live.job,profile=live.profile}
        return {me=live,state=state,tickets=Config.Tickets,cameras=cameras,radio=Config.Radio.channels,map=Config.Map,framework=Bridge.name,title=Config.Title}
    end)
    if openLocks[src]==token then openLocks[src]=nil end
    if not ok then error(result,0) end
    return result
end
local function schoolAccess(src)
    local p=Bridge.player(src)
    if PoliceSchool.isStudent(p) then
        p.id=tostring(p.id);p.group=Config.School.group;p.student=true
        return p
    end
    p=identity(src)
    p.id=tostring(p.id);p.student=false
    return p
end
handlers.schoolSelf=function(src)
    local p=schoolAccess(src)
    return {student=p.student,name=p.name,rank=p.rank}
end
local careerContext={
    authorized=authorized,schoolAccess=schoolAccess,top=PoliceCareer.top,canRole=PoliceCareer.canRole,
    webhook=PoliceCareer.webhook,rate=rate,fail=fail,text=text,decode=decode,requireText=requireText
}
PoliceCareer.install(handlers,careerContext)
PoliceTraining.install(handlers,careerContext)
PoliceCertificates.install(handlers,careerContext)
PoliceEducation.install(handlers,careerContext)
PoliceLookServer.install(handlers,{
    authorized=authorized,rate=rate,fail=fail,text=text,decode=decode,requireText=requireText
})
handlers.logout=function(src) local p=authorized(src); sessions[src]=nil; radioMembers[src]=nil; removeMember(src); audit(p,'Logget ud','MDT'); push(p.group); return true end
handlers.refresh=function(src) local p=authorized(src); return {me=p,state=snapshot(p),cameras=cameraList(p)} end
handlers.people=function(src,d) authorized(src); return Bridge.people(text(d.query,80)) end
handlers.vehicles=function(src,d) authorized(src); return Bridge.vehicles(text(d.query,80)) end
handlers.person=function(src,d)
    local p=authorized(src); local id=requireText(d.id,100)
    local person=MySQL.single.await('SELECT notes,photo FROM police_tablet_persons WHERE identifier=? AND group_name=?',{id,p.group}) or {notes='',photo=''}
    person.id=id; person.look=PoliceLookServer.summary(id); person.offenses=MySQL.query.await('SELECT * FROM police_tablet_offenses WHERE identifier=? AND group_name=? ORDER BY id DESC LIMIT 200',{id,p.group})
    return person
end
handlers.savePerson=function(src,d)
    local p=authorized(src); local id=requireText(d.id,100); local photo=text(d.photo,500)
    if photo~='' and not photo:match('^https://') then fail('Billedlinket skal begynde med https://.') end
    MySQL.update.await('INSERT INTO police_tablet_persons (identifier,group_name,notes,photo) VALUES (?,?,?,?) ON DUPLICATE KEY UPDATE notes=VALUES(notes),photo=VALUES(photo)',{id,p.group,text(d.notes,12000),photo})
    audit(p,'Personkort opdateret',id); return true
end
handlers.offense=function(src,d)
    local p=authorized(src); local ticket
    for _,t in ipairs(Config.Tickets) do if t.id==d.ticket then ticket=t end end
    if not ticket then fail('Ukendt bødetakst.') end
    local id=requireText(d.id,100)
    local n=MySQL.insert.await('INSERT INTO police_tablet_offenses (identifier,group_name,ticket,title,fine,jail,note,author) VALUES (?,?,?,?,?,?,?,?)',{id,p.group,ticket.id,ticket.title,ticket.fine,ticket.jail,text(d.note,4000),p.name})
    audit(p,'Forseelse registreret',id..' / '..ticket.title); return {id=n,fine=ticket.fine,jail=ticket.jail}
end
handlers.deleteOffense=function(src,d)
    local p=authorized(src); admin(p)
    MySQL.update.await('DELETE FROM police_tablet_offenses WHERE id=? AND group_name=?',{tonumber(d.id) or 0,p.group})
    audit(p,'Forseelse slettet',d.id); return true
end
local function cleanPayload(kind,d)
    d=type(d)=='table' and d or {}
    if kind=='case' then
        local charges,totalFine,totalJail={},0,0
        if type(d.charges)=='table' then
            local seen={}
            for _,id in ipairs(d.charges) do
                if #charges>=30 then break end
                for _,ticket in ipairs(Config.Tickets) do
                    if ticket.id==id and not seen[id] then
                        seen[id]=true
                        local charge={id=ticket.id,title=ticket.title,fine=tonumber(ticket.fine) or 0,jail=tonumber(ticket.jail) or 0}
                        charges[#charges+1]=charge; totalFine=totalFine+charge.fine; totalJail=totalJail+charge.jail
                        break
                    end
                end
            end
        end
        return {description=text(d.description,14000),person=text(d.person,100),plate=text(d.plate,20),evidence=text(d.evidence,8000),charges=charges,totalFine=totalFine,totalJail=totalJail}
    elseif kind=='bolo' then return {type=d.type=='vehicle' and 'vehicle' or 'person',subject=requireText(d.subject,100),reason=requireText(d.reason,5000),photo=text(d.photo,500)}
    elseif kind=='warrant' then return {targetType=d.targetType=='vehicle' and 'vehicle' or 'person',subject=requireText(d.subject,100),reason=requireText(d.reason,5000),caseId=text(d.caseId,30)}
    elseif kind=='application' then return {openingId=tonumber(d.openingId),experience=text(d.experience,8000),motivation=requireText(d.motivation,8000)}
    elseif kind=='opening' then
        local slots=math.floor(tonumber(d.slots) or 1)
        if slots<1 or slots>50 then fail('Antal pladser skal være mellem 1 og 50.') end
        return {department=requireText(d.department,80),description=text(d.description,5000),requirements=text(d.requirements,5000),slots=slots}
    elseif kind=='report' then return {description=requireText(d.description,14000),person=text(d.person,100),evidence=text(d.evidence,8000)}
    elseif kind=='certificate' then return {person=requireText(d.person,100),type=requireText(d.type,80),description=text(d.description,8000),expires=text(d.expires,30)}
    elseif kind=='camera' then
        local c={}; for _,k in ipairs({'x','y','z','rotX','rotZ'}) do local n=tonumber(d[k]); if not n or n~=n or math.abs(n)>20000 then fail('Ugyldige kamerakoordinater.') end; c[k]=n end; return c
    elseif kind=='drawing' then
        if type(d.points)~='table' or #d.points<2 or #d.points>100 then fail('En tegning kræver 2–100 punkter.') end
        local pts={}; for _,v in ipairs(d.points) do if type(v)~='table' or type(v.x)~='number' or type(v.y)~='number' or v.x~=v.x or v.y~=v.y or math.abs(v.x)>20000 or math.abs(v.y)>20000 then fail('Ugyldig tegning.') end; pts[#pts+1]={x=v.x,y=v.y} end
        return {points=pts,color='#15dab1',shape=d.shape=='polygon' and 'polygon' or 'line'}
    end
    fail('Ukendt posttype.')
end
handlers.saveDocument=function(src,d)
    local p=authorized(src); rate(src,'write',12,10)
    local kind=text(d.kind,30); local title=requireText(d.title,180)
    if kind=='camera' or kind=='certificate' or kind=='opening' then admin(p) end
    local payload=cleanPayload(kind,d.payload); payload.authorName=p.name
    if kind=='application' then
        if not payload.openingId then fail('Vælg en åben stilling at søge.') end
        local opening=document(p,payload.openingId,'opening')
        if opening.status~='active' then fail('Stillingen er lukket. Opdatér listen og vælg en åben stilling.') end
        payload.role=opening.title; payload.department=opening.payload.department
        title='Ansøgning · '..opening.title
        local duplicate=MySQL.scalar.await("SELECT id FROM police_tablet_documents WHERE kind='application' AND group_name=? AND author=? AND status='active' AND JSON_UNQUOTE(JSON_EXTRACT(payload,'$.openingId'))=? LIMIT 1",{p.group,p.id,tostring(opening.id)})
        if duplicate and tonumber(duplicate)~=tonumber(d.id) then fail('Du har allerede en ansøgning til denne stilling, som afventer svar.') end
    end
    local id
    if d.id then
        local old=document(p,d.id,kind)
        if kind=='application' and old.author~=p.id then admin(p) end
        if kind=='application' and old.status~='active' then fail('Behandlede ansøgninger kan ikke ændres.') end
        local changed=MySQL.update.await('UPDATE police_tablet_documents SET title=?,payload=?,revision=revision+1 WHERE id=? AND group_name=? AND revision=?',{title,json.encode(payload),old.id,p.group,tonumber(d.revision) or 0})
        if changed==0 then fail('Posten er ændret af en kollega. Genindlæs før du gemmer.') end; id=old.id
    else id=MySQL.insert.await('INSERT INTO police_tablet_documents (kind,group_name,title,payload,author) VALUES (?,?,?,?,?)',{kind,p.group,title,json.encode(payload),p.id}) end
    audit(p,'Gemt '..kind,'#'..id..' '..title); push(p.group); return {id=id}
end
handlers.caseCharges=function(src,d)
    local p=authorized(src); rate(src,'write',12,10)
    local r=document(p,d.id,'case'); local person=requireText(d.person,100)
    local charges,totalFine,totalJail={},0,0; local seen={}
    if type(d.charges)~='table' or #d.charges<1 then fail('Vælg mindst én sigtelse.') end
    if #d.charges>30 then fail('En sag kan højst have 30 sigtelser.') end
    for _,id in ipairs(d.charges) do
        local found
        for _,ticket in ipairs(Config.Tickets) do if ticket.id==id then found=ticket; break end end
        if not found then fail('En af sigtelserne findes ikke længere i bødetaksterne.') end
        if not seen[id] then
            seen[id]=true; local fine=tonumber(found.fine) or 0; local jail=tonumber(found.jail) or 0
            charges[#charges+1]={id=found.id,title=found.title,fine=fine,jail=jail}; totalFine=totalFine+fine; totalJail=totalJail+jail
        end
    end
    r.payload.person=person; r.payload.charges=charges; r.payload.totalFine=totalFine; r.payload.totalJail=totalJail
    local n=MySQL.update.await('UPDATE police_tablet_documents SET payload=?,revision=revision+1 WHERE id=? AND group_name=? AND revision=?',{json.encode(r.payload),r.id,p.group,r.revision})
    if n==0 then fail('Sagen er ændret. Genindlæs og prøv igen.') end
    local receipt={caseId=r.id,personId=person,charges=charges,totalFine=totalFine,totalJail=totalJail,reference=resource..':case:'..r.id..':revision:'..(r.revision+1),department=p.group,officer=p.name}
    TriggerEvent('police_tablet:chargesSubmitted',src,receipt)
    audit(p,'Bødeinfo sendt','Sag #'..r.id..' · '..person..' · '..totalFine..' kr.'); push(p.group)
    return receipt
end
handlers.statusDocument=function(src,d)
    local p=authorized(src); local r=document(p,d.id)
    local allowed={case={active=true,closed=true},bolo={active=true,archived=true},warrant={executed=true,cancelled=true},alert={active=true,archived=true},application={accepted=true,rejected=true},opening={active=true,closed=true},camera={active=true,offline=true}}
    if not allowed[r.kind] or not allowed[r.kind][d.status] then fail('Ugyldig status.') end
    if r.kind=='application' or r.kind=='opening' or r.kind=='camera' then admin(p) end
    if r.kind=='warrant' then if r.status~='active' then fail('Kendelsen er allerede afsluttet.') end; if d.status=='cancelled' then admin(p) end end
    if r.kind=='application' and r.status~='active' then fail('Ansøgningen er allerede behandlet.') end
    if r.kind=='application' and d.status=='accepted' and r.payload.openingId then
        local opening=document(p,r.payload.openingId,'opening')
        if opening.status~='active' then fail('Stillingsopslaget er lukket. Genåbn det, før ansøgningen kan godkendes.') end
        local filled=tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM police_tablet_documents WHERE kind='application' AND group_name=? AND status='accepted' AND JSON_UNQUOTE(JSON_EXTRACT(payload,'$.openingId'))=?",{p.group,tostring(opening.id)})) or 0
        if filled>=(tonumber(opening.payload.slots) or 1) then fail('Alle pladser i stillingen er allerede besat.') end
    end
    local n=MySQL.update.await('UPDATE police_tablet_documents SET status=?,revision=revision+1 WHERE id=? AND group_name=? AND revision=?',{d.status,r.id,p.group,tonumber(d.revision) or 0})
    if n==0 then fail('Posten er ændret. Genindlæs og prøv igen.') end
    if r.kind=='application' and d.status=='accepted' then
        local a=MySQL.single.await('SELECT profile FROM police_tablet_accounts WHERE identifier=?',{r.author})
        if a then local profile=decode(a.profile); profile.division=r.payload.department or r.payload.role; profile.position=r.payload.role; profile.dispatcher=r.payload.role:lower()=='dispatcher'
            MySQL.update.await('UPDATE police_tablet_accounts SET profile=? WHERE identifier=?',{json.encode(profile),r.author})
            for _,s in pairs(sessions) do if s.id==r.author then s.profile=profile end end
        end
    end
    audit(p,'Status '..d.status,'#'..r.id); push(p.group); return true
end
handlers.deleteDocument=function(src,d)
    local p=authorized(src); admin(p); local r=document(p,d.id)
    MySQL.update.await("UPDATE police_tablet_documents SET status='deleted',revision=revision+1 WHERE id=? AND group_name=?",{r.id,p.group})
    audit(p,'Post slettet','#'..r.id); push(p.group); return true
end
handlers.createAlert=function(src,d)
    local p=authorized(src); rate(src,'write',12,10); local c=coords(src)
    local id=saveAlert(p.group,{title=requireText(d.title,180),description=text(d.description,4000),priority=d.priority,coords=c,location=text(d.location)},p.id)
    audit(p,'Hændelse oprettet','#'..id); return {id=id}
end
handlers.assignAlert=function(src,d)
    local p=authorized(src); local r=document(p,d.id,'alert'); if r.status~='active' then fail('Hændelsen er arkiveret.') end
    local u=units[text(d.unit,100)]; if not u or u.group~=p.group then fail('Vælg en enhed på vagt.') end
    local assigned=r.payload.assigned or {}; local found=false
    for _,id in ipairs(assigned) do if id==u.id then found=true; break end end
    local desired=d.assigned
    if desired==nil then desired=not found end
    if type(desired)~='boolean' then fail('Ugyldig tilknytning.') end
    if desired==found then return true end
    if desired then assigned[#assigned+1]=u.id
    else for i=#assigned,1,-1 do if assigned[i]==u.id then table.remove(assigned,i) end end end
    r.payload.assigned=assigned
    local n=MySQL.update.await('UPDATE police_tablet_documents SET payload=?,revision=revision+1 WHERE id=? AND revision=?',{json.encode(r.payload),r.id,r.revision})
    if n==0 then fail('Hændelsen er ændret. Prøv igen.') end
    if desired then u.status='På vej' end
    audit(p,desired and 'Enhed tilknyttet' or 'Enhed fjernet','#'..r.id..' / '..u.name); push(p.group); return true
end
handlers.unit=function(src,d)
    local p=authorized(src); local action=d.action
    if action=='create' then
        removeMember(src); local id=p.id; units[id]={id=id,group=p.group,name=requireText(d.name,30),status='Ledig',radio=1,members={src},coords=coords(src)}
    elseif action=='leave' then removeMember(src)
    elseif action=='join' then
        local u=units[text(d.id,100)]; if not u or u.group~=p.group or #u.members>=6 then fail('Enheden er ikke tilgængelig.') end
        removeMember(src); u.members[#u.members+1]=src
    elseif action=='move' then
        local target=tonumber(d.source); local targetP=identity(target)
        local u=units[text(d.id,100)]
        if not u or u.group~=p.group or targetP.group~=p.group or #u.members>=6 then fail('Kan ikke flytte betjenten til denne enhed.') end
        removeMember(target); u.members[#u.members+1]=target
    elseif action=='edit' then
        local u=units[text(d.id,100)]; if not u or u.group~=p.group then fail('Enheden findes ikke.') end
        u.name=requireText(d.name,30)
        local statuses={['Ledig']=true,['På vej']=true,['På stedet']=true,['Optaget']=true}; if not statuses[d.status] then fail('Ukendt enhedsstatus.') end; u.status=d.status
        local channel=tonumber(d.radio); local valid=false; for _,c in ipairs(Config.Radio.channels) do if c==channel then valid=true end end
        if not valid then fail('Ugyldig radiokanal.') end
        u.radio=channel
        for _,member in ipairs(u.members) do TriggerClientEvent('police_tablet:radio',member,channel) end
    else fail('Ukendt enhedshandling.') end
    audit(p,'Enhed '..text(action),text(d.name or d.id)); push(p.group); return true
end
handlers.radio=function(src,d)
    local p=authorized(src); local channel=tonumber(d.channel); local valid=false
    for _,c in ipairs(Config.Radio.channels) do if c==channel then valid=true end end; if not valid then fail('Ukendt radiokanal.') end
    radioMembers[src]={group=p.group,channel=channel}
    local own=unitFor(src); if own then own.radio=channel end
    TriggerClientEvent('police_tablet:radio',src,channel); audit(p,'Radio tilsluttet',channel); push(p.group); return true
end
handlers.plateHit=function(src,d)
    authorized(src); rate(src,'plate',8,10)
    return {hit=exports[resource]:LogPlateHit(src,text(d.plate,20))}
end
handlers.respond=function(src,d)
    local p=authorized(src); local u=unitFor(src)
    if not u then handlers.unit(src,{action='create',name=p.profile.callsign~='' and p.profile.callsign or 'ENHED-'..src}); u=unitFor(src) end
    local alert=document(p,d.id,'alert'); local assigned=alert.payload.assigned or {}
    for _,id in ipairs(assigned) do if id==u.id then return alert.payload end end
    handlers.assignAlert(src,{id=alert.id,unit=u.id}); return alert.payload
end
handlers.speedReceipt=function(src,d)
    local p=authorized(src); rate(src,'receipt',2,10)
    local speed=tonumber(d.speed); if not speed or speed<0 or speed>700 then fail('Ugyldig hastighedsmåling.') end
    local c=coords(src); local plate=requireText(d.plate,20)
    local payload={description=('Hastighedsmåling: %.0f km/t\nNummerplade: %s\nBetjent: %s\nPosition: %.1f, %.1f\nTidspunkt (server): %s'):format(speed,plate,p.name,c.x,c.y,os.date('%Y-%m-%d %H:%M:%S')),person='',evidence='',authorName=p.name}
    local id=MySQL.insert.await("INSERT INTO police_tablet_documents (kind,group_name,title,payload,author) VALUES ('report',?,?,?,?)",{p.group,'Hastighedskontrol · '..plate,json.encode(payload),p.id})
    audit(p,'Radarkvittering gemt','#'..id..' / '..plate); push(p.group); return {id=id}
end
handlers.camera=function(src,d)
    local p=authorized(src); for _,c in ipairs(cameraList(p)) do if tostring(c.id)==tostring(d.id) then
        if not c.online then fail('Kameraet er offline.') end; audit(p,'Kamera åbnet',c.name); return c
    end end; fail('Kameraet findes ikke.')
end
handlers.bodycam=function(src,d)
    local p=authorized(src); local target=tonumber(d.source); local t=identity(target); local u=unitFor(target)
    if t.group~=p.group or not u then fail('Enheden er ikke på vagt.') end
    audit(p,'Bodycam åbnet',t.name); return {source=target,name=t.name}
end
handlers.employees=function(src)
    local p=authorized(src); local out={}
    local online={}; for _,e in ipairs(Bridge.employees()) do if Config.Jobs[e.job].group==p.group then online[e.id]=e end end
    -- Historical tablet accounts are visible only if previously audited in this job group.
    local rows=MySQL.query.await('SELECT a.identifier,a.profile FROM police_tablet_accounts a WHERE EXISTS (SELECT 1 FROM police_tablet_audit l WHERE l.actor=a.identifier AND l.group_name=?)',{p.group})
    for _,r in ipairs(rows) do local e=online[r.identifier] or {id=r.identifier,name=r.identifier,rank='Offline',job='',grade=0}; e.profile=decode(r.profile); e.online=online[r.identifier]~=nil; out[#out+1]=e; online[r.identifier]=nil end
    for _,e in pairs(online) do e.online=true; e.profile={}; out[#out+1]=e end; return out
end
handlers.employee=function(src,d)
    local p=authorized(src); admin(p); local id=requireText(d.id,100)
    local linked=MySQL.scalar.await('SELECT id FROM police_tablet_audit WHERE actor=? AND group_name=? LIMIT 1',{id,p.group}); if not linked then fail('Medarbejderen har ikke en tabletkonto i denne afdeling.') end
    local a=MySQL.single.await('SELECT profile FROM police_tablet_accounts WHERE identifier=?',{id}); if not a then fail('Kontoen findes ikke.') end
    if d.grade~=nil then
        local target=tonumber(d.source); if not target then fail('Rangændring kræver en online medarbejder.') end
        local t=identity(target); local g=tonumber(d.grade)
        if t.id~=id or t.group~=p.group or not g or g%1~=0 or g<0 or g>p.grade or t.grade>p.grade or target==src then fail('Ugyldig rangændring.') end
        if not Bridge.setGrade(target,g) then fail('Denne rang findes ikke, eller adapteren understøtter ikke ændringen.') end
    end
    local profile=decode(a.profile); profile.callsign=text(d.callsign,30); profile.division=text(d.division,80); if d.dispatcher~=nil then profile.dispatcher=d.dispatcher==true end
    MySQL.update.await('UPDATE police_tablet_accounts SET profile=? WHERE identifier=?',{json.encode(profile),id})
    for _,s in pairs(sessions) do if s.id==id then s.profile=profile end end
    audit(p,'Medarbejder opdateret',id); push(p.group); return true
end
handlers.hire=function(src,d)
    local p=authorized(src); admin(p)
    local target,grade=tonumber(d.source),tonumber(d.grade)
    if not target or not GetPlayerName(target) or target==src or not grade or grade%1~=0 or grade<0 or grade>p.grade then fail('Ugyldigt server-id eller rang.') end
    if not Bridge.hire(target,p.job,grade) then fail('Medarbejderen kunne ikke ansættes. Kontrollér framework og rang.') end
    audit(p,'Medarbejder ansat',GetPlayerName(target)..' / rang '..grade); push(p.group); return true
end
handlers.captureScreenshot=function(src,d)
    local p=authorized(src); rate(src,'screenshot',3,60)
    if GetResourceState('screenshot-basic')~='started' then fail('Kamerabilleder kræver screenshot-basic.') end
    local waiting=promise.new(); local complete=false
    exports['screenshot-basic']:requestClientScreenshot(src,{encoding='jpg',quality=0.65},function(err,image)
        if complete then return end; complete=true; waiting:resolve({error=err,image=image})
    end)
    SetTimeout(12000,function() if not complete then complete=true; waiting:resolve({error='timeout'}) end end)
    local shot=Citizen.Await(waiting); if shot.error then fail('Kamerabilledet kunne ikke hentes. Prøv igen.') end
    local current=authorized(src); if current.id~=p.id then fail('Sessionen er ændret. Åbn kameraet igen.') end
    local image=shot.image
    if type(image)~='string' or #image>1500000 or not image:match('^data:image/jpeg;base64,[%w%+/=]+$') then fail('Ugyldigt billede. Kun JPEG under 1,5 MB.') end
    local id=MySQL.insert.await('INSERT INTO police_tablet_evidence (group_name,author,image) VALUES (?,?,?)',{p.group,p.id,image})
    local payload={description='Kamerabillede · '..text(d.camera),evidence='mdt:evidence:'..id,authorName=p.name,person=''}
    MySQL.insert.await("INSERT INTO police_tablet_documents (kind,group_name,title,payload,author) VALUES ('report',?,?,?,?)",{p.group,'Kamerabillede · '..text(d.camera,100),json.encode(payload),p.id})
    audit(p,'Kamerabillede gemt','#'..id); push(p.group); return {id=id}
end
handlers.evidence=function(src,d)
    local p=authorized(src); local r=MySQL.single.await('SELECT image FROM police_tablet_evidence WHERE id=? AND group_name=?',{tonumber(d.id) or 0,p.group})
    if not r then fail('Bevisbilledet findes ikke.') end; audit(p,'Bevisbillede åbnet','#'..text(d.id)); return r
end
handlers.profile=function(src,d)
    local p=authorized(src); local profile=p.profile; profile.callsign=text(d.callsign,30)
    MySQL.update.await('UPDATE police_tablet_accounts SET profile=? WHERE identifier=?',{json.encode(profile),p.id}); audit(p,'Profil opdateret',p.id); return true
end
handlers.logs=function(src) local p=authorized(src); return MySQL.query.await('SELECT id,actor_name,action,target,created_at FROM police_tablet_audit WHERE group_name=? ORDER BY id DESC LIMIT 200',{p.group}) end
handlers.statistics=function(src)
    local p=authorized(src)
    local c=MySQL.scalar.await("SELECT COUNT(*) FROM police_tablet_documents WHERE kind='case' AND group_name=? AND status<>'deleted'",{p.group})
    local fines=MySQL.scalar.await('SELECT COALESCE(SUM(fine),0) FROM police_tablet_offenses WHERE group_name=?',{p.group})
    local people=Bridge.name=='esx' and MySQL.scalar.await('SELECT COUNT(*) FROM users') or (Bridge.name=='qb' or Bridge.name=='qbox') and MySQL.scalar.await('SELECT COUNT(*) FROM players') or #Bridge.people('')
    local monthly={}; for i=1,12 do monthly[i]=0 end
    local rows=MySQL.query.await("SELECT MONTH(created_at) AS month,COUNT(*) AS total FROM police_tablet_documents WHERE kind='case' AND group_name=? AND status<>'deleted' AND YEAR(created_at)=YEAR(CURRENT_DATE()) GROUP BY MONTH(created_at)",{p.group})
    for _,r in ipairs(rows) do monthly[tonumber(r.month)]=tonumber(r.total) end
    local totals=MySQL.query.await('SELECT title,COUNT(*) AS total,SUM(fine) AS fine,SUM(jail) AS jail FROM police_tablet_offenses WHERE group_name=? GROUP BY title ORDER BY fine DESC',{p.group})
    return {cases=c,fines=fines,people=people,monthly=monthly,offenses=totals}
end

RegisterNetEvent('police_tablet:request',function(id,action,data)
    local src=source; if type(id)~='number' or type(action)~='string' or type(data)~='table' then return end
    local ok,result=pcall(function()
        if not ready then fail('Databasen starter. Prøv igen om lidt.') end
        rate(src,'request',35,5)
        if not handlers[action] then fail('Ukendt handling.') end
        if #json.encode(data)>40000 then fail('Anmodningen er for stor.') end
        local before
        if action~='bootstrap' and action:sub(1,6)~='school' and action~='characterLookSave' and action~='careerInbox' and action~='careerInboxAck' then before=authorized(src) end
        local response=handlers[action](src,data)
        if before and action~='logout' then
            local after=authorized(src)
            if after.id~=before.id or after.group~=before.group or after.admin~=before.admin then fail('Din adgang har ændret sig.') end
        end
        return response
    end)
    if not ok then
        local msg=type(result)=='table' and result.public or 'Handlingen kunne ikke gennemføres. Kontrollér serverkonsollen.'
        if type(result)~='table' then print(('[Police Tablet] %s: %s'):format(action,tostring(result))) end
        TriggerClientEvent('police_tablet:response',src,id,{ok=false,error=msg})
    elseif action=='evidence' then TriggerLatentClientEvent('police_tablet:response',src,128000,id,{ok=true,data=result})
    else TriggerClientEvent('police_tablet:response',src,id,{ok=true,data=result}) end
end)
RegisterNetEvent('police_tablet:automaticAlert',function(kind,details)
    local src=source; if not ready or (kind~='shooting' and kind~='external') then return end
    local now=os.time(); if now-(lastAlerts[src] or 0)<Config.AutoAlerts.cooldownSeconds then return end
    if kind=='shooting' and not Config.AutoAlerts.shooting then return end
    lastAlerts[src]=now
    local ok,c=pcall(coords,src); if not ok then return end
    local groups={}; for _,j in pairs(Config.Jobs) do groups[j.group]=true end
    for group in pairs(groups) do saveAlert(group,{title=kind=='shooting' and 'Skud affyret' or text(type(details)=='table' and details.title or 'Hændelse'),priority='high',description='Automatisk indberetning',location=text(type(details)=='table' and details.location),coords=c},'alarm') end
end)
for _,command in ipairs({'112','112anon'}) do RegisterCommand(command,function(src,args)
    if src==0 or not ready then return end
    local ok=pcall(function() rate(src,'112',2,60); local c=coords(src); local groups={}; for _,j in pairs(Config.Jobs) do groups[j.group]=true end
        for g in pairs(groups) do saveAlert(g,{title=command=='112anon' and 'Anonym henvendelse' or '112 · Borgerhenvendelse',description=requireText(table.concat(args,' '),4000),priority='medium',coords=c,location=command=='112anon' and 'Anonym borger' or GetPlayerName(src)},command=='112anon' and 'anonymous' or 'citizen') end
    end)
    TriggerClientEvent('police_tablet:notification',src,ok and 'Din henvendelse er sendt.' or 'Brug /'..command..' [besked]. Vent mellem henvendelser.')
end,false) end
AddEventHandler('playerDropped',function()
    local src=source; sessions[src]=nil; radioMembers[src]=nil; openLocks[src]=nil; lastAlerts[src]=nil; removeMember(src)
    for k in pairs(limits) do if k:sub(1,#tostring(src)+1)==tostring(src)..':' then limits[k]=nil end end
end)
exports('CreateAlert',function(group,data) if not ready then return nil end; return saveAlert(group,data,'export') end)
exports('GetBOLOs',function(group) if not ready then return {} end; local out=MySQL.query.await("SELECT * FROM police_tablet_documents WHERE kind='bolo' AND group_name=? AND status='active'",{group}); for _,r in ipairs(out) do doc(r) end; return out end)
exports('LogPlateHit',function(src,plate)
    if not ready then return false end
    local ok,p=pcall(identity,src); if not ok then return false end
    local list=MySQL.query.await("SELECT * FROM police_tablet_documents WHERE kind='bolo' AND group_name=? AND status='active'",{p.group})
    for _,r in ipairs(list) do local d=decode(r.payload); if d.type=='vehicle' and text(d.subject):gsub('%s',''):upper()==text(plate):gsub('%s',''):upper() then audit(p,'Nummerpladehit',plate); return true end end
    return false
end)
RegisterCommand('mdtreset',function(src,args)
    if src~=0 and not IsPlayerAceAllowed(src,Config.AdminAce) then return end
    local target=tonumber(args[1]); if not target then print('Brug mdtreset [server-id].') return end
    local ok,p=pcall(identity,target); if ok then
        openLocks[target]=nil; sessions[target]=nil; radioMembers[target]=nil; removeMember(target)
        TriggerClientEvent('police_tablet:close',target); print('[Police Tablet] Tablettens session lukket for '..p.name)
    end
end,true)
MySQL.ready(function()
    local ok,err=pcall(function()
        for _,name in ipairs({'database','career','training','certificates','education'}) do
            local sql=assert(LoadResourceFile(resource,'install/'..name..'.sql'),'Missing migration: '..name)
            for statement in sql:gmatch('([^;]+);') do if statement:find('%S') then MySQL.query.await(statement) end end
        end
        PoliceEducation.initialize()
        Bridge.init(); ready=true
    end)
    if not ok then print('[Police Tablet] Opstart mislykkedes: '..tostring(err)) else print('[Police Tablet] Klar · '..Bridge.name) end
end)
CreateThread(function()
    while true do Wait(Config.UnitUpdateSeconds*1000)
        if ready then
            local groups={}
            for src in pairs(sessions) do local ok,p=pcall(authorized,src); if not ok then sessions[src]=nil; radioMembers[src]=nil; removeMember(src); TriggerClientEvent('police_tablet:close',src) else groups[p.group]=true end end
            for _,u in pairs(units) do local leader=u.members[1]; if leader then local ok,c=pcall(coords,leader); if ok then u.coords=c end end end
            for g in pairs(groups) do
                local data=publicUnits(g)
                local radios=publicRadioMembers(g)
                for src in pairs(sessions) do local ok,p=pcall(authorized,src); if ok and p.group==g then TriggerClientEvent('police_tablet:units',src,{units=data,radioMembers=radios}) end end
            end
        end
    end
end)

