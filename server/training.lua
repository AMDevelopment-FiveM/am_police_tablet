PoliceTraining={}
function PoliceTraining.install(handlers,ctx)
    local columns='id,target_id,target_name,title,details,location,scheduled_at,creator_id,creator_name,status,revision'
    local function integer(v,min,max)
        local n=tonumber(v)
        if not n or n~=n or n<min or n>max or n%1~=0 then return nil end
        return n
    end
    local function clean(v,max)
        if type(v)~='string' then return '' end
        local s=ctx.text(v,max):gsub('[%z\1-\8\11\12\14-\31\127]','')
        -- Do not persist a trailing partial UTF-8 character after a byte limit.
        while #s>0 and not utf8.len(s) do s=s:sub(1,-2) end
        return s:match('^%s*(.-)%s*$') or ''
    end
    local function name(v)
        local s=clean(v,120):gsub('[\r\n]+',' ')
        return s~='' and s or 'Ukendt karakter'
    end
    local function actor(src)
        local p=ctx.schoolAccess(src)
        if not p or not p.id or not p.group then ctx.fail('Du har ikke adgang til træningsplanen.') end
        return p
    end
    local function student(p)
        return p.student==true or PoliceSchool.isStudent(p)==true
    end
    local function top(p)
        return not student(p) and ctx.top(p)==true
    end
    local function canTrain(p)
        return not student(p) and (ctx.top(p)==true or ctx.canRole(p,'trainer')==true)
    end
    local function trainer(src)
        local p=actor(src)
        if not canTrain(p) then ctx.fail('Kun trænere og øverste ledelse kan planlægge træning.') end
        return p
    end
    local function recheck(src,p,privileged)
        local current=privileged and trainer(src) or actor(src)
        if tostring(current.id)~=tostring(p.id) or current.group~=p.group or student(current)~=student(p) then
            ctx.fail('Din rolle er ændret. Åbn træningsplanen igen.')
        end
        return current
    end
    local function onlineStudents(group)
        local rows,seen={},{}
        for _,raw in ipairs(GetPlayers()) do
            local ok,p=pcall(ctx.schoolAccess,tonumber(raw))
            if ok and p and p.id and p.group==group and student(p) then
                local id=tostring(p.id)
                if #id<=100 and not seen[id] then
                    seen[id]=true
                    rows[#rows+1]={id=id,name=name(p.name)}
                end
            end
        end
        table.sort(rows,function(a,b) if a.name==b.name then return a.id<b.id end return a.name<b.name end)
        return rows
    end
    local function view(row,manages,hasTop,viewer)
        return {id=tonumber(row.id),targetId=manages and row.target_id or nil,
            targetName=manages and row.target_name or nil,personal=row.target_id~=nil,
            title=row.title,details=row.details,location=row.location,scheduledAt=tonumber(row.scheduled_at),
            trainer=row.creator_name,status=row.status,revision=manages and tonumber(row.revision) or nil,
            canEdit=manages and (hasTop or tostring(row.creator_id)==viewer)}
    end
    local function notify(kind,details)
        local action=({new='Ny polititræning',update='Polititræning opdateret',cancelled='Polititræning aflyst'})[kind]
        if not action or type(ctx.webhook)~='function' then return end
        -- Only public, fixed-field scheduling details leave the game, never a private student's ID/name or notes.
        local date=os.date('!%d-%m-%Y %H:%M UTC',details.time)
        local message=('%s: %s\nTid: %s\nSted: %s'):format(action,
            (details.title:gsub('[\r\n]+',' ')),date,(details.location:gsub('[\r\n]+',' ')))
        local ok=pcall(ctx.webhook,'training',message)
        if not ok then print('[police_tablet] Discord-opslag for træning kunne ikke sendes.') end
    end
    handlers.schoolTrainingList=function(src,d)
        ctx.rate(src,'training_read',15,15)
        local p=actor(src)
        local manages=canTrain(p)
        local hasTop=top(p)
        local archived=d.archived==true
        local now=os.time()
        local page=integer(d.page or 0,0,10000) or 0
        local values={p.group}
        local filters='group_name=?'
        if not manages then
            filters=filters..' AND (target_id IS NULL OR target_id=?)'
            values[#values+1]=tostring(p.id)
        end
        local order
        if archived then
            filters=filters.." AND (status<>'scheduled' OR scheduled_at<?)"
            order='scheduled_at DESC, id DESC'
        else
            filters=filters.." AND status='scheduled' AND scheduled_at>=?"
            order='scheduled_at ASC, id ASC'
        end
        values[#values+1]=now
        values[#values+1]=page*25
        local rows=MySQL.query.await('SELECT '..columns..' FROM police_tablet_training WHERE '..filters..
            ' ORDER BY '..order..' LIMIT 26 OFFSET ?',values) or {}
        local live=recheck(src,p,false)
        -- If the request was scoped as staff, don't reveal staff-scoped records after a role change.
        if manages and (not canTrain(live) or hasTop~=top(live)) then ctx.fail('Din rolle er ændret. Opdatér træningsplanen.') end
        local upcoming={}
        for i=1,math.min(#rows,25) do upcoming[i]=view(rows[i],manages,hasTop,tostring(p.id)) end
        return {items=upcoming,canManage=manages,hasMore=#rows>25,page=page}
    end
    handlers.schoolTrainingStudents=function(src)
        ctx.rate(src,'training_read',15,15)
        local p=trainer(src)
        local students=onlineStudents(p.group)
        recheck(src,p,true)
        return students
    end
    handlers.schoolTrainingSave=function(src,d)
        ctx.rate(src,'training_write',7,30)
        local p=trainer(src)
        local existing,id
        if d.id~=nil then
            id=integer(d.id,1,9007199254740991)
            if not id then ctx.fail('Ugyldig træning.') end
            existing=MySQL.single.await('SELECT '..columns..' FROM police_tablet_training WHERE id=? AND group_name=?',{id,p.group})
            if not existing or existing.status~='scheduled' or (not top(p) and tostring(existing.creator_id)~=tostring(p.id)) then
                ctx.fail('Træningen findes ikke, eller du må ikke ændre den.')
            end
            if integer(d.revision,1,4294967295)~=tonumber(existing.revision) then ctx.fail('Træningen er ændret. Opdatér først.') end
        end
        local title,details,location=clean(d.title,120):gsub('[\r\n]+',' '),clean(d.details,2500),clean(d.location,160):gsub('[\r\n]+',' ')
        if title=='' or location=='' then ctx.fail('Udfyld titel og mødested.') end
        local now=os.time()
        local time=integer(d.scheduledAt,now+1,now+180*86400)
        if not time then ctx.fail('Vælg en træningstid i fremtiden, højst 180 dage frem.') end
        local target,targetName=clean(d.targetId,100),nil
        if target~='' then
            if existing and target==existing.target_id then
                targetName=existing.target_name
            else
                for _,s in ipairs(onlineStudents(p.group)) do if s.id==target then targetName=s.name; break end end
                if not targetName then ctx.fail('Vælg en elev, der er online i din politiskole.') end
            end
        else
            target=nil
        end
        p=recheck(src,p,true)
        if existing and not top(p) and tostring(existing.creator_id)~=tostring(p.id) then
            ctx.fail('Du må ikke længere ændre denne træning.')
        end
        if existing then
            local changed=MySQL.update.await('UPDATE police_tablet_training SET target_id=NULLIF(?,\'\'),target_name=NULLIF(?,\'\'),title=?,details=?,location=?,scheduled_at=?,revision=revision+1 WHERE id=? AND group_name=? AND revision=? AND status=\'scheduled\'',
                {target or '',targetName or '',title,details,location,time,id,p.group,existing.revision})
            if changed~=1 then ctx.fail('Træningen er ændret. Opdatér først.') end
        else
            id=MySQL.insert.await('INSERT INTO police_tablet_training (group_name,target_id,target_name,title,details,location,scheduled_at,creator_id,creator_name) VALUES (?,NULLIF(?,\'\'),NULLIF(?,\'\'),?,?,?,?,?,?)',
                {p.group,target or '',targetName or '',title,details,location,time,tostring(p.id),name(p.name)})
            if not id or tonumber(id)<1 then ctx.fail('Træningen blev ikke gemt.') end
        end
        if not target then
            notify(existing and 'update' or 'new',{title=title,location=location,time=time})
        elseif existing and not existing.target_id then
            notify('cancelled',{title=existing.title,location=existing.location,time=tonumber(existing.scheduled_at)})
        end
        return {id=tonumber(id)}
    end
    handlers.schoolTrainingStatus=function(src,d)
        ctx.rate(src,'training_write',7,30)
        local p=trainer(src)
        local id=integer(d.id,1,9007199254740991)
        if not id or (d.status~='cancelled' and d.status~='completed') then ctx.fail('Ugyldig handling.') end
        local existing=MySQL.single.await('SELECT '..columns..' FROM police_tablet_training WHERE id=? AND group_name=?',{id,p.group})
        if not existing or existing.status~='scheduled' or (not top(p) and tostring(existing.creator_id)~=tostring(p.id)) then
            ctx.fail('Træningen findes ikke, eller du må ikke ændre den.')
        end
        if integer(d.revision,1,4294967295)~=tonumber(existing.revision) then ctx.fail('Træningen er ændret. Opdatér først.') end
        if d.status=='completed' and tonumber(existing.scheduled_at)>os.time() then ctx.fail('Træningen kan først afsluttes efter start.') end
        p=recheck(src,p,true)
        if not top(p) and tostring(existing.creator_id)~=tostring(p.id) then ctx.fail('Du må ikke længere ændre denne træning.') end
        local changed=MySQL.update.await("UPDATE police_tablet_training SET status=?,revision=revision+1 WHERE id=? AND group_name=? AND revision=? AND status='scheduled'",
            {d.status,id,p.group,existing.revision})
        if changed~=1 then ctx.fail('Træningen er ændret. Opdatér først.') end
        if d.status=='cancelled' and not existing.target_id then
            notify('cancelled',{title=existing.title,location=existing.location,time=tonumber(existing.scheduled_at)})
        end
        return true
    end
end
