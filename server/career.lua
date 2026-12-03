PoliceCareer={}
function PoliceCareer.top(p)
    local threshold=p and Config.Career.topGrades[p.job]
    local grade=p and tonumber(p.grade)
    return type(threshold)=='number' and grade~=nil and grade>=threshold and not PoliceSchool.isStudent(p)
end
function PoliceCareer.roles(p)
    local roles={}
    for _,r in ipairs(MySQL.query.await("SELECT DISTINCT granted_role FROM police_tablet_career_applications WHERE group_name=? AND character_id=? AND status='approved' AND granted_role IS NOT NULL",{p.group,p.id}) or {}) do
        roles[r.granted_role]=true
    end
    for _,r in ipairs(MySQL.query.await('SELECT role_key,allowed FROM police_tablet_career_grants WHERE group_name=? AND character_id=?',{p.group,p.id}) or {}) do
        roles[r.role_key]=tonumber(r.allowed)==1 or nil
    end
    return roles
end
function PoliceCareer.canRole(p,role)
    if not p or not p.group or not p.id or not role then return false end
    return PoliceCareer.roles(p)[role]==true
end
function PoliceCareer.webhook(kind,message)
    local key=({training='police_tablet_discord_training',approved='police_tablet_discord_approved'})[kind]
    if not key then return end
    local url=GetConvar(key,'')
    if not url:match('^https://discord%.com/api/webhooks/%d+/[%w_-]+$') then return end
    local content=tostring(message or ''):sub(1,1700)
    while #content>0 and not utf8.len(content) do content=content:sub(1,-2) end
    local ok=pcall(PerformHttpRequest,url,function(status)
        if type(status)~='number' or status<200 or status>=300 then print(('[Police Tablet] Discord %s: HTTP %s'):format(kind,tostring(status))) end
    end,'POST','{"content":'..json.encode(content)..',"allowed_mentions":{"parse":[]}}',{['Content-Type']='application/json'},{followLocation=false})
    if not ok then print(('[Police Tablet] Discord %s kunne ikke køres.'):format(kind)) end
end
function PoliceCareer.install(handlers,ctx)
    local fail,text,rate=ctx.fail,ctx.text,ctx.rate
    local function top(p)
        if not PoliceCareer.top(p) then fail('Denne handling kræver øverste politirang.') end
    end
    local function character(src)
        local p=Bridge.applicant(src)
        if not p or not p.id then fail('Karakteren er ikke klar.') end
        p.id=tostring(p.id)
        return p
    end
    local function checked(src,p)
        local current=ctx.schoolAccess(src)
        if current.id~=p.id or current.group~=p.group or current.job~=p.job or current.grade~=p.grade then fail('Din adgang har ændret sig.') end
    end
    local function roles(group)
        local out={}
        for _,r in ipairs(Config.Career.baseRoles) do out[#out+1]={id=r.id,title=r.title} end
        for _,r in ipairs(MySQL.query.await('SELECT role_key,title FROM police_tablet_career_roles WHERE group_name=? ORDER BY title LIMIT 120',{group}) or {}) do
            out[#out+1]={id=r.role_key,title=r.title}
        end
        return out
    end
    local function roleSet(list)
        local out={}
        for _,r in ipairs(list) do out[r.id]=true end
        return out
    end
    local function picks(raw,allowed,limit)
        local out,seen={},{}
        if type(raw)~='table' then return out end
        for _,id in ipairs(raw) do
            id=tostring(id)
            if not allowed[id] then fail('Et valgt krav findes ikke længere.') end
            if not seen[id] then
                if #out>=limit then fail('Der er for mange valgte krav.') end
                out[#out+1]=id;seen[id]=true
            end
        end
        return out
    end
    local function template(p,id)
        local r=MySQL.single.await('SELECT * FROM police_tablet_career_templates WHERE id=? AND group_name=?',{tonumber(id) or 0,p.group})
        if not r then fail('Ansøgningsopslaget findes ikke.') end
        r.form=ctx.decode(r.payload);r.payload=nil
        return r
    end
    local function rowFor(p,id)
        local r=MySQL.single.await('SELECT * FROM police_tablet_career_applications WHERE id=? AND group_name=?',{tonumber(id) or 0,p.group})
        if not r then fail('Ansøgningen findes ikke.') end
        return r
    end
    local function allowedRole(have,requirements)
        for _,id in ipairs(requirements or {}) do if have[id] then return true end end
        return false
    end
    local function canReview(p,t,have)
        return PoliceCareer.top(p) or (not PoliceSchool.isStudent(p) and allowedRole(have,t.form.reviewers))
    end
    local function eligibility(p,t,have)
        if tonumber(t.active)~=1 then return false,'Opslaget er lukket.' end
        local f=t.form
        if f.job and f.job~='' and p.job~=f.job then return false,'Dit framework-job matcher ikke opslaget.' end
        if f.minGrade and (tonumber(p.grade) or -1)<f.minGrade then return false,'Din framework-rang er for lav.' end
        if #(f.eligible or {})>0 and not allowedRole(have,f.eligible) then return false,'Du har ikke en af de tilladte tabletroller.' end
        for _,id in ipairs(f.certificates or {}) do
            if not PoliceCertificates.owns(p.id,p.group,id) then return false,'Du mangler et krævet, gyldigt certifikat.' end
        end
        return true
    end
    handlers.schoolCareerHome=function(src)
        local p=ctx.schoolAccess(src)
        local my=PoliceCareer.roles(p)
        local catalog=roles(p.group)
        local ts=MySQL.query.await('SELECT id,title,payload,active,revision FROM police_tablet_career_templates WHERE group_name=? ORDER BY id DESC LIMIT 100',{p.group}) or {}
        local own=MySQL.query.await('SELECT id,template_id,status FROM police_tablet_career_applications WHERE group_name=? AND character_id=? ORDER BY id DESC LIMIT 100',{p.group,p.id}) or {}
        local topRank=PoliceCareer.top(p);local review=false
        local items={}
        for _,t in ipairs(ts) do
            t.form=ctx.decode(t.payload);t.payload=nil
            local can=canReview(p,t,my)
            review=review or can
            if tonumber(t.active)==1 or topRank or can then items[#items+1]={id=t.id,title=t.title,active=tonumber(t.active)==1,review=can} end
        end
        checked(src,p)
        return {items=items,mine=own,roles=catalog,ownRoles=my,review=review or topRank,top=topRank,certificates=PoliceCertificates.catalog(p.group)}
    end
    handlers.schoolCareerTemplate=function(src,d)
        local p=ctx.schoolAccess(src);local t=template(p,d.id)
        local have=PoliceCareer.roles(p)
        local available,reason=eligibility(p,t,have)
        local review=canReview(p,t,have)
        if tonumber(t.active)~=1 and not review then fail('Opslaget er lukket.') end
        local f=t.form
        local own=MySQL.single.await('SELECT id,status FROM police_tablet_career_applications WHERE template_id=? AND character_id=?',{t.id,p.id})
        checked(src,p)
        return {id=t.id,title=t.title,revision=t.revision,active=tonumber(t.active)==1,available=available,reason=reason,
            own=own or false,review=review,form=PoliceCareer.top(p) and f or {
                description=f.description,questions=f.questions,certificates=f.certificates,minGrade=f.minGrade,job=f.job,eligible=f.eligible
            }}
    end
    handlers.schoolCareerSaveTemplate=function(src,d)
        local p=ctx.schoolAccess(src);top(p);rate(src,'career_forms',8,60)
        local title=ctx.requireText(d.title,150)
        local roleIds=roleSet(roles(p.group));local certs={}
        for _,c in ipairs(PoliceCertificates.catalog(p.group)) do certs[tostring(c.id)]=true end
        local questions={}
        if type(d.questions)~='table' then fail('Tilføj mindst ét spørgsmål.') end
        for _,q in ipairs(d.questions) do
            if #questions>=10 or type(q)~='table' then fail('Der kan højst være ti spørgsmål.') end
            questions[#questions+1]={title=ctx.requireText(q.title,220),required=q.required==true}
        end
        if #questions==0 then fail('Tilføj mindst ét spørgsmål.') end
        local minimum=d.minGrade~='' and tonumber(d.minGrade) or nil
        if (d.minGrade~=nil and d.minGrade~='' and not minimum) or (minimum and (minimum<0 or minimum>100 or minimum%1~=0)) then fail('Ugyldig minimumsrang.') end
        local job=text(d.job,60)
        if job~='' and not job:match('^[%w_]+$') then fail('Ugyldigt framework-job.') end
        local award=text(d.award,64)
        if award~='' and not roleIds[award] then fail('Den valgte tabletrolle findes ikke.') end
        local form={description=text(d.description,2400),questions=questions,
            eligible=picks(d.eligible,roleIds,20),reviewers=picks(d.reviewers,roleIds,20),
            certificates=picks(d.certificates,certs,12),minGrade=minimum,job=job,award=award}
        checked(src,p)
        local active=d.active==false and 0 or 1
        if d.id then
            local r=template(p,d.id)
            if tonumber(d.revision)~=tonumber(r.revision) then fail('Opslaget er ændret. Hent det igen.') end
            local n=MySQL.update.await('UPDATE police_tablet_career_templates SET title=?,payload=?,active=?,revision=revision+1 WHERE id=? AND group_name=? AND revision=?',
                {title,json.encode(form),active,r.id,p.group,r.revision})
            if n~=1 then fail('Opslaget er ændret. Hent det igen.') end
            return {id=r.id}
        end
        return {id=MySQL.insert.await('INSERT INTO police_tablet_career_templates (group_name,title,payload,active) VALUES (?,?,?,?)',{p.group,title,json.encode(form),active})}
    end
    handlers.schoolCareerSubmit=function(src,d)
        local p=ctx.schoolAccess(src);rate(src,'career_apply',6,60)
        local t=template(p,d.id)
        if tonumber(t.revision)~=tonumber(d.revision) then fail('Opslaget er ændret. Åbn det igen.') end
        local yes,why=eligibility(p,t,PoliceCareer.roles(p));if not yes then fail(why) end
        local answers={}
        for i,q in ipairs(t.form.questions or {}) do
            local value=text(type(d.answers)=='table' and d.answers[i],2000)
            if q.required and not value:find('%S') then fail('Besvar alle påkrævede spørgsmål.') end
            answers[i]={question=q.title,answer=value}
        end
        checked(src,p)
        local form={title=t.title,answers=answers,award=t.form.award}
        local n=MySQL.update.await([[
            INSERT IGNORE INTO police_tablet_career_applications (group_name,template_id,character_id,character_name,payload)
            SELECT group_name,id,?,?,? FROM police_tablet_career_templates WHERE id=? AND group_name=? AND revision=? AND active=1
        ]],{p.id,text(p.name,120),json.encode(form),t.id,p.group,t.revision})
        if n~=1 then fail('Du har søgt før, eller opslaget er ændret.') end
        return true
    end
    handlers.schoolCareerQueue=function(src,d)
        local p=ctx.schoolAccess(src)
        local have=PoliceCareer.roles(p)
        local list=MySQL.query.await('SELECT id,title,payload FROM police_tablet_career_templates WHERE group_name=? ORDER BY id DESC',{p.group}) or {}
        local visible={}
        for _,t in ipairs(list) do
            t.form=ctx.decode(t.payload)
            if canReview(p,t,have) then visible[#visible+1]=tonumber(t.id) end
        end
        if #visible==0 then return {items={},more=false,page=0} end
        local requested=tonumber(d.page) or 0
        local page=(requested==requested and math.type(requested)) and math.floor(math.max(0,math.min(1000,requested))) or 0
        local markers={};local args={p.group}
        for _,id in ipairs(visible) do markers[#markers+1]='?';args[#args+1]=id end
        local state=d.archive==true and "status<>'pending'" or "status='pending'"
        local rows=MySQL.query.await('SELECT id,template_id,character_name,status,payload FROM police_tablet_career_applications WHERE group_name=? AND template_id IN ('..
            table.concat(markers,',')..') AND '..state..' ORDER BY id DESC LIMIT 41 OFFSET '..(page*40),args) or {}
        local more=#rows>40;if more then rows[41]=nil end
        for _,r in ipairs(rows) do r.title=ctx.decode(r.payload).title;r.payload=nil end
        checked(src,p)
        return {items=rows,more=more,page=page}
    end
    handlers.schoolCareerApplication=function(src,d)
        local p=ctx.schoolAccess(src);local row=rowFor(p,d.id)
        local t=template(p,row.template_id)
        local review=canReview(p,t,PoliceCareer.roles(p)) and row.character_id~=p.id
        if not review and p.id~=row.character_id then fail('Du kan ikke læse denne ansøgning.') end
        checked(src,p)
        return {id=row.id,revision=row.revision,character=row.character_name,status=row.status,
            form=ctx.decode(row.payload),canReview=review,granted=row.granted_role}
    end
    handlers.schoolCareerReview=function(src,d)
        local p=ctx.schoolAccess(src);rate(src,'career_review',12,60)
        local row=rowFor(p,d.id);local t=template(p,row.template_id)
        if p.id==row.character_id or not canReview(p,t,PoliceCareer.roles(p)) then fail('Du kan ikke behandle denne ansøgning.') end
        if row.status~='pending' or tonumber(row.revision)~=tonumber(d.revision) then fail('Ansøgningen er allerede behandlet.') end
        local status=d.status
        if status~='approved' and status~='rejected' then fail('Ugyldig afgørelse.') end
        local form=ctx.decode(row.payload)
        form.decision=text(d.note,1500);form.reviewer=text(p.name,120)
        local role=status=='approved' and text(form.award,64) or ''
        checked(src,p)
        local n=MySQL.update.await("UPDATE police_tablet_career_applications SET status=?,payload=?,granted_role=NULLIF(?,''),revision=revision+1 WHERE id=? AND group_name=? AND revision=? AND status='pending'",
            {status,json.encode(form),role,row.id,p.group,row.revision})
        if n~=1 then fail('Ansøgningen er allerede behandlet.') end
        if status=='approved' then
            PoliceCareer.webhook('approved',('Godkendt: %s · %s'):format(text(row.character_name,120),text(form.title,150)))
        end
        return true
    end
    handlers.schoolCareerRoleCreate=function(src,d)
        local p=ctx.schoolAccess(src);top(p);rate(src,'career_roles',10,60)
        local id=text(d.id,64):lower()
        if not id:match('^custom_[a-z0-9_]+$') then fail('Rollen skal have et id som custom_mc_instruktor.') end
        local title=ctx.requireText(d.title,120)
        checked(src,p)
        MySQL.update.await('INSERT INTO police_tablet_career_roles (group_name,role_key,title) VALUES (?,?,?) ON DUPLICATE KEY UPDATE title=VALUES(title)',{p.group,id,title})
        return true
    end
    handlers.schoolCareerRoleTarget=function(src,d)
        local p=ctx.schoolAccess(src);top(p);rate(src,'career_lookup',15,30)
        local who=ctx.requireText(d.id,100)
        local found
        for _,x in ipairs(Bridge.people(who) or {}) do if tostring(x.id)==who then found=x;break end end
        if not found then fail('Karakter-id findes ikke i personregistret.') end
        local roleMap=PoliceCareer.roles({id=who,group=p.group})
        checked(src,p)
        return {id=who,name=found.name,roles=roleMap}
    end
    handlers.schoolCareerRoleGrant=function(src,d)
        local p=ctx.schoolAccess(src);top(p);rate(src,'career_roles',10,60)
        local who=ctx.requireText(d.id,100)
        local role=text(d.role,64)
        if not roleSet(roles(p.group))[role] or type(d.allowed)~='boolean' then fail('Ugyldig rolle.') end
        local valid=false
        for _,x in ipairs(Bridge.people(who) or {}) do if tostring(x.id)==who then valid=true;break end end
        if not valid then fail('Karakter-id findes ikke i personregistret.') end
        checked(src,p)
        MySQL.update.await('INSERT INTO police_tablet_career_grants (group_name,character_id,role_key,allowed) VALUES (?,?,?,?) ON DUPLICATE KEY UPDATE allowed=VALUES(allowed)',
            {p.group,who,role,d.allowed and 1 or 0})
        return true
    end
    handlers.careerInbox=function(src)
        local p=character(src)
        local list=MySQL.query.await("SELECT id,payload FROM police_tablet_career_applications WHERE character_id=? AND status='approved' AND notified_at IS NULL ORDER BY id ASC LIMIT 20",{p.id}) or {}
        if p.id~=character(src).id then fail('Karakteren er ændret.') end
        for _,r in ipairs(list) do r.title=ctx.decode(r.payload).title;r.payload=nil end
        return {character=p.id,items=list}
    end
    handlers.careerInboxAck=function(src,d)
        local p=character(src)
        if text(d.character,100)~=p.id then return false end
        MySQL.update.await("UPDATE police_tablet_career_applications SET notified_at=CURRENT_TIMESTAMP WHERE id=? AND character_id=? AND status='approved' AND notified_at IS NULL",
            {tonumber(d.id) or 0,p.id})
        return true
    end
end
