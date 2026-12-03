PoliceSchool={}
function PoliceSchool.isStudent(p)
    if not p or not p.job then return false end
    local school=Config.School
    if school.studentJobs[p.job]==true then return true end
    local grades=school.studentGrades[p.job]
    if not grades then return false end
    local name=tostring(p.gradeName or ''):lower()
    local label=tostring(p.rank or ''):lower()
    return grades[p.grade]==true or grades[name]==true or grades[label]==true
end
function PoliceSchool.install(handlers,ctx)
    local text,fail,rate=ctx.text,ctx.fail,ctx.rate
    local transitions={
        submitted={interview=true,rejected=true},
        interview={academy=true,rejected=true},
        academy={passed=true,rejected=true},
        passed={hired=true}
    }
    local function applicant(src)
        local p=Bridge.applicant(src)
        if not p or not p.id or not p.name then fail('Din karakter er ikke klar.') end
        p.id=tostring(p.id)
        if #p.id>100 then fail('Karakter-id er for langt.') end
        return p
    end
    local function staff(src)
        local p=ctx.identity(src)
        ctx.admin(p)
        if p.group~=Config.School.group then fail('Du har ikke adgang til politiskolens ledelse.') end
        return p
    end
    local function find(id)
        return MySQL.single.await('SELECT * FROM police_tablet_school WHERE applicant_id=?',{id})
    end
    local function sameApplicant(src,p)
        if applicant(src).id~=p.id then fail('Din karakter har ændret sig.') end
    end
    local function sameStaff(src,p)
        local now=staff(src)
        if now.id~=p.id or now.group~=p.group then fail('Din karakter eller dit job har ændret sig.') end
    end
    local function view(row,includeId)
        if not row then return false end
        return {id=includeId and row.applicant_id or nil,name=row.applicant_name,status=row.status,
            revision=tonumber(row.revision),form=ctx.decode(row.payload),updated=row.updated_at}
    end
    local function history(form,status,actor,note)
        local log=type(form.history)=='table' and form.history or {}
        log[#log+1]={status=status,by=actor,note=note or '',at=os.date('!%Y-%m-%d %H:%M UTC')}
        while #log>30 do table.remove(log,1) end
        form.history=log
    end
    local function update(row,status,form,name)
        local n=MySQL.update.await('UPDATE police_tablet_school SET status=?,payload=?,applicant_name=?,revision=revision+1 WHERE applicant_id=? AND revision=?',
            {status,json.encode(form),name or row.applicant_name,row.applicant_id,row.revision})
        if n~=1 then fail('Ansøgningen er ændret. Opdatér siden og prøv igen.') end
    end
    handlers.schoolSelf=function(src)
        local p=applicant(src)
        local row=find(p.id)
        sameApplicant(src,p)
        local student=PoliceSchool.isStudent(Bridge.player(src))
        local isStaff=pcall(staff,src)
        local application=view(row)
        local officer=pcall(ctx.identity,src)
        local moduleAccess=student or officer
        if application and not moduleAccess then application.form.modules=nil end
        return {application=application,modules=moduleAccess and Config.School.modules or {},staff=isStaff,student=student,moduleAccess=moduleAccess}

    end
    handlers.schoolApply=function(src,d)
        rate(src,'school_apply',3,120)
        local p=applicant(src)
        local row=find(p.id)
        if row and row.status~='rejected' and row.status~='withdrawn' then fail('Du har allerede en ansøgning.') end
        local form={motivation=ctx.requireText(d.motivation,3000),experience=text(d.experience,1500),
            contact=text(d.contact,250),modules={}}
        if row then form.history=ctx.decode(row.payload).history end
        history(form,'submitted','Ansøger')
        sameApplicant(src,p)
        if row then update(row,'submitted',form,text(p.name,100))
        else
            local n=MySQL.update.await('INSERT IGNORE INTO police_tablet_school (applicant_id,applicant_name,status,payload) VALUES (?,?,?,?)',
                {p.id,text(p.name,100),'submitted',json.encode(form)})
            if n~=1 then fail('Du har allerede en ansøgning. Opdatér siden.') end
        end
        return true
    end
    handlers.schoolWithdraw=function(src,d)
        rate(src,'school_write',8,20)
        local p=applicant(src); local row=find(p.id)
        if not row or (row.status~='submitted' and row.status~='interview' and row.status~='academy') then fail('Ansøgningen kan ikke trækkes tilbage her.') end
        if tonumber(d.revision)~=tonumber(row.revision) then fail('Ansøgningen er ændret. Opdatér siden.') end
        local form=ctx.decode(row.payload)
        history(form,'withdrawn','Ansøger')
        sameApplicant(src,p); update(row,'withdrawn',form); return true
    end
    handlers.schoolQueue=function(src,d)
        local p=staff(src)
        local closed=d.archived==true
        local clause=closed and "status IN ('rejected','withdrawn','hired')" or "status IN ('submitted','interview','academy','passed')"
        local page=math.max(0,math.min(1000,math.floor(tonumber(d.page) or 0)))
        local rows=MySQL.query.await('SELECT applicant_id,applicant_name,status,revision,updated_at FROM police_tablet_school WHERE '..clause..
            ' ORDER BY updated_at DESC, applicant_id ASC LIMIT 41 OFFSET '..(page*40)) or {}
        local more=#rows>40; if more then rows[41]=nil end
        sameStaff(src,p)
        local items={}
        for _,r in ipairs(rows) do items[#items+1]={id=r.applicant_id,name=r.applicant_name,status=r.status,updated=r.updated_at} end
        return {items=items,more=more,page=page}
    end
    handlers.schoolDetail=function(src,d)
        local p=staff(src); local row=find(ctx.requireText(d.id,100))
        sameStaff(src,p)
        if not row then fail('Ansøgningen findes ikke.') end
        return view(row,true)
    end
    handlers.schoolReview=function(src,d)
        rate(src,'school_write',8,20)
        local p=staff(src); local row=find(ctx.requireText(d.id,100))
        if not row or tonumber(d.revision)~=tonumber(row.revision) then fail('Ansøgningen er ændret. Opdatér siden.') end
        local form=ctx.decode(row.payload)
        local note=text(d.note,1500)
        local nextStatus=text(d.status,24)
        if row.status=='academy' and nextStatus=='progress' then
            local done={}
            for _,m in ipairs(Config.School.modules) do
                if type(d.modules)=='table' and d.modules[m.id]==true then done[m.id]=true end
            end
            form.modules=done
            history(form,'progress',p.name,note)
            sameStaff(src,p); update(row,row.status,form); return true
        end
        if not (transitions[row.status] and transitions[row.status][nextStatus]) then fail('Det næste trin er ikke muligt fra denne status.') end
        if nextStatus=='interview' then
            form.interview=ctx.requireText(d.interview,180)
        elseif nextStatus=='academy' then
            local eligible=false
            for _,sid in ipairs(GetPlayers()) do
                local player=Bridge.player(tonumber(sid))
                if player and tostring(player.id)==row.applicant_id and PoliceSchool.isStudent(player) then eligible=true; break end
            end
            if not eligible then fail('Ansøgeren skal være online og have et konfigureret elevjob eller en elevrang.') end
            form.modules={}
        elseif nextStatus=='passed' then
            for _,m in ipairs(Config.School.modules) do
                if not form.modules or form.modules[m.id]~=true then fail('Alle skolemoduler skal være godkendt først.') end
            end
        elseif nextStatus=='rejected' then
            note=ctx.requireText(d.note,1500)
        elseif nextStatus=='hired' then
            local confirmed=false
            for _,sid in ipairs(GetPlayers()) do
                local officer=Bridge.player(tonumber(sid))
                if officer and tostring(officer.id)==row.applicant_id and not PoliceSchool.isStudent(officer) and Config.Jobs[officer.job] and Config.Jobs[officer.job].group==Config.School.group then
                    confirmed=true; break
                end
            end
            if not confirmed then fail('Ansøgeren skal være online og først have et politijob via Medarbejdere.') end
        end
        history(form,nextStatus,p.name,note)
        sameStaff(src,p); update(row,nextStatus,form); return true
    end
end
