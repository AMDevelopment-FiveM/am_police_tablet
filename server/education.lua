PoliceEducation={}
local defaultOwner='@police_tablet_school'
local defaultDesign={
    title='Politiskolen – Bestået',subtitle='Rigspolitiet · Uddannelsesbevis',
    body='Indehaveren har gennemført de obligatoriske skolemoduler og bestået politiskolens afsluttende prøve.',
    theme='gold',badge='graduation'
}
function PoliceEducation.initialize()
    if tonumber(Config.School.examCertificateTemplate) then return end
    local group=Config.School.group
    local existing=MySQL.scalar.await('SELECT id FROM police_tablet_cert_templates WHERE group_name=? AND created_by=? ORDER BY id LIMIT 1',{group,defaultOwner})
    if not existing then
        local d=defaultDesign
        MySQL.insert.await('INSERT INTO police_tablet_cert_templates (group_name,title,subtitle,body,theme,badge,validity_days,active,created_by) VALUES (?,?,?,?,?,?,0,1,?)',
            {group,d.title,d.subtitle,d.body,d.theme,d.badge,defaultOwner})
    end
end
function PoliceEducation.install(handlers,ctx)
    local fail,text,rate=ctx.fail,ctx.text,ctx.rate
    local function actor(src)
        local p=ctx.schoolAccess(src)
        if p.group~=Config.School.group then fail('Du har ikke adgang til denne politiskole.') end
        return p
    end
    local function trainer(src)
        local p=actor(src)
        if p.student or (not ctx.top(p) and not ctx.canRole(p,'trainer')) then fail('Uddannelseskort for andre kræver træneradgang.') end
        return p
    end
    local function recheck(src,p,permission)
        local now=permission(src)
        if now.id~=p.id or now.group~=p.group or now.student~=p.student then fail('Din adgang har ændret sig.') end
        return now
    end
    local function modules()
        local result,index={},{}
        for _,m in ipairs(Config.School.modules or {}) do
            if type(m.id)=='string' and #m.id<=60 and m.id:match('^[a-zA-Z0-9_]+$') and not index[m.id] then
                local entry={id=m.id,label=text(m.label,120),required=m.required~=false}
                index[m.id]=entry;result[#result+1]=entry
            end
        end
        return result,index
    end
    local function card(group,id)
        return MySQL.single.await('SELECT * FROM police_tablet_education WHERE group_name=? AND student_id=?',{group,id})
    end
    local function online(group)
        local result={}
        for _,sid in ipairs(GetPlayers()) do
            local ok,p=pcall(actor,tonumber(sid))
            if ok and p.student and p.group==group then result[p.id]=p end
        end
        return result
    end
    local function ensure(p)
        local row=card(p.group,p.id)
        if row then return row end
        MySQL.update.await('INSERT IGNORE INTO police_tablet_education (group_name,student_id,student_name,modules) VALUES (?,?,?,?)',
            {p.group,p.id,text(p.name,140),json.encode({})})
        return card(p.group,p.id)
    end
    local function readiness(defs,progress)
        local required,completed=0,0
        for _,m in ipairs(defs) do
            if m.required then
                required=required+1
                if progress[m.id] and progress[m.id].passed==true then completed=completed+1 end
            end
        end
        return required>0 and completed==required,required,completed
    end
    local function public(row,defs)
        if not row then return false end
        local progress=ctx.decode(row.modules);local safe={}
        for _,m in ipairs(defs) do
            local item=progress[m.id]
            if type(item)=='table' then safe[m.id]={passed=item.passed==true,note=item.note,trainer=item.trainer,at=item.at} end
        end
        local ready,total,done=readiness(defs,safe)
        local cert=false
        if row.certificate_id then
            local award=MySQL.single.await('SELECT id,design,issued_epoch,expires_epoch,revoked_epoch FROM police_tablet_cert_awards WHERE id=? AND group_name=? AND holder_id=?',
                {row.certificate_id,row.group_name,row.student_id})
            if award then
                local design=ctx.decode(award.design)
                cert={id=award.id,title=design.title,issued=award.issued_epoch,expires=award.expires_epoch,revoked=award.revoked_epoch}
            end
        end
        return {id=row.student_id,name=row.student_name,revision=tonumber(row.revision),progress=safe,ready=ready,total=total,done=done,
            exam={status=row.exam_status,note=row.exam_note,trainer=row.exam_actor,at=row.exam_epoch,attempts=row.attempt_count},certificate=cert}
    end
    local function allowedTemplate(p)
        local configured=tonumber(Config.School.examCertificateTemplate)
        local row
        if configured then
            row=MySQL.single.await('SELECT * FROM police_tablet_cert_templates WHERE group_name=? AND id=? AND active=1',{p.group,configured})
        else
            row=MySQL.single.await('SELECT * FROM police_tablet_cert_templates WHERE group_name=? AND created_by=? AND active=1 ORDER BY id LIMIT 1',{p.group,defaultOwner})
        end
        if not row then fail('Skolecertifikatets skabelon er deaktiveret eller findes ikke.') end
        return row
    end
    handlers.schoolEducationSelf=function(src)
        rate(src,'education_read',18,20)
        local p=actor(src)
        local defs=modules()
        local row=p.student and ensure(p) or card(p.group,p.id)
        local own=public(row,defs)
        local canManage=not p.student and (ctx.top(p) or ctx.canRole(p,'trainer')) or false
        recheck(src,p,canManage and trainer or actor)
        return {student=p.student,card=own,modules=defs,canManage=canManage}
    end
    handlers.schoolEducationList=function(src)
        rate(src,'education_read',18,20)
        local p=trainer(src)
        local roster=online(p.group)
        local result={}
        for _,r in ipairs(MySQL.query.await('SELECT student_id,student_name,exam_status FROM police_tablet_education WHERE group_name=? ORDER BY updated_at DESC LIMIT 200',{p.group}) or {}) do
            result[r.student_id]={id=r.student_id,name=r.student_name,status=r.exam_status,online=roster[r.student_id]~=nil}
        end
        for _,target in pairs(roster) do
            if not result[target.id] then result[target.id]={id=target.id,name=target.name,online=true,status='pending'} end
        end
        local items={}
        for _,r in pairs(result) do items[#items+1]=r end
        table.sort(items,function(a,b)
            if a.online~=b.online then return a.online end
            local x,y=a.name:lower(),b.name:lower()
            return x==y and a.id<b.id or x<y
        end)
        recheck(src,p,trainer)
        return items
    end
    handlers.schoolEducationStudent=function(src,d)
        rate(src,'education_read',18,20)
        local p=trainer(src);local id=ctx.requireText(d.id,100)
        local target=online(p.group)[id]
        local row=target and ensure(target) or card(p.group,id)
        if not row then fail('Eleven findes ikke i politiskolen.') end
        local defs=modules()
        local view=public(row,defs)
        recheck(src,p,trainer)
        return {card=view,modules=defs,online=target~=nil}
    end
    local function writable(src,d)
        rate(src,'education_write',12,30)
        local p=trainer(src)
        local id=ctx.requireText(d.id,100)
        local target=online(p.group)[id]
        if not target then fail('Eleven skal være online med den korrekte elevrang.') end
        local row=ensure(target)
        if not row or tonumber(row.revision)~=tonumber(d.revision) then fail('Kortet er opdateret. Genindlæs og prøv igen.') end
        if row.exam_status=='passed' then fail('Uddannelseskortet er afsluttet.') end
        return p,target,row
    end
    local function checkWrite(src,p,target)
        local live=recheck(src,p,trainer)
        local ready=online(p.group)[target.id]
        if not ready then fail('Elevens rolle er ændret.') end
        return live,ready
    end
    handlers.schoolEducationModule=function(src,d)
        local p,target,row=writable(src,d)
        local _,index=modules()
        local key=text(d.module,60)
        if not index[key] or type(d.passed)~='boolean' then fail('Ugyldigt modul eller resultat.') end
        local live=checkWrite(src,p,target)
        local current=ctx.decode(row.modules)
        current[key]={passed=d.passed,note=text(d.note,650),trainer=text(live.name,140),at=os.time()}
        local n=MySQL.update.await('UPDATE police_tablet_education SET modules=?,student_name=?,revision=revision+1 WHERE group_name=? AND student_id=? AND revision=?',
            {json.encode(current),text(target.name,140),p.group,target.id,row.revision})
        if n~=1 then fail('Kortet er opdateret. Genindlæs og prøv igen.') end
        return true
    end
    handlers.schoolEducationExam=function(src,d)
        local p,target,row=writable(src,d)
        local defs=modules()
        if not readiness(defs,ctx.decode(row.modules)) then fail('Alle obligatoriske moduler skal være godkendt først.') end
        if d.result~='passed' and d.result~='failed' then fail('Ugyldigt eksamensresultat.') end
        local note=text(d.note,900)
        if d.result=='failed' then note=ctx.requireText(d.note,900) end
        local when=os.time()
        if d.result=='failed' then
            local examiner=checkWrite(src,p,target)
            local n=MySQL.update.await("UPDATE police_tablet_education SET exam_status='failed',exam_note=?,exam_actor=?,exam_epoch=?,attempt_count=attempt_count+1,revision=revision+1 WHERE group_name=? AND student_id=? AND revision=?",
                {note,text(examiner.name,140),when,p.group,target.id,row.revision})
            if n~=1 then fail('Kortet er opdateret. Genindlæs og prøv igen.') end
            return true
        end
        local template=allowedTemplate(p)
        local token=MySQL.scalar.await('SELECT UUID()')
        if type(token)~='string' or #token~=36 then fail('Certifikatet kunne ikke klargøres.') end
        local examiner,student=checkWrite(src,p,target)
        local design={title=template.title,subtitle=template.subtitle,body=template.body,theme=template.theme,badge=template.badge}
        local days=tonumber(template.validity_days) or 0
        -- A compare-and-swap card update gates the award in the same transaction.
        local ok=MySQL.transaction.await({
            {query="UPDATE police_tablet_education SET exam_status='passed',exam_note=?,exam_actor=?,exam_epoch=?,student_name=?,attempt_count=attempt_count+1,graduation_token=?,revision=revision+1 WHERE group_name=? AND student_id=? AND revision=? AND exam_status<>'passed'",
             values={note,text(examiner.name,140),when,text(student.name,140),token,p.group,target.id,row.revision}},
            {query="INSERT INTO police_tablet_cert_awards (group_name,template_id,holder_id,holder_name,issuer_name,issuer_id,design,note,issued_epoch,expires_epoch) SELECT group_name,?,student_id,student_name,?,?,?,'Udstedt ved bestået skoleeksamen',?,? FROM police_tablet_education WHERE group_name=? AND student_id=? AND graduation_token=?",
             values={template.id,text(examiner.name,140),examiner.id,json.encode(design),when,days>0 and when+days*86400 or 0,p.group,target.id,token}},
            {query='UPDATE police_tablet_education SET certificate_id=LAST_INSERT_ID() WHERE group_name=? AND student_id=? AND graduation_token=?',
             values={p.group,target.id,token}}
        })
        if not ok then fail('Eksamen blev ikke gemt. Prøv igen.') end
        local updated=card(p.group,target.id)
        if not updated or updated.graduation_token~=token or not updated.certificate_id then fail('Kortet er opdateret. Genindlæs og prøv igen.') end
        return {certificate=updated.certificate_id}
    end
end
