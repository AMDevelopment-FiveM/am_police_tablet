PoliceCertificates={}
local THEMES={navy=true,gold=true,emerald=true,platinum=true}
local BADGES={shield=true,motorcycle=true,star=true,graduation=true}
local function isOn(value)
    return value==true or tonumber(value)==1
end
local function numberId(value)
    local n=tonumber(value)
    if n and n>=1 and n<=4294967295 and n%1==0 then return n end
end
function PoliceCertificates.catalog(group)
    return MySQL.query.await('SELECT id,title FROM police_tablet_cert_templates WHERE group_name=? AND active=1 ORDER BY title,id LIMIT 100',{group}) or {}
end
function PoliceCertificates.owns(id,group,templateId)
    local n=numberId(templateId)
    if not n then return false end
    return MySQL.scalar.await('SELECT id FROM police_tablet_cert_awards WHERE group_name=? AND holder_id=? AND template_id=? AND revoked_epoch=0 AND (expires_epoch=0 OR expires_epoch>?) LIMIT 1',
        {group,tostring(id),n,os.time()})~=nil
end
function PoliceCertificates.install(handlers,ctx)
    local function top(p) return ctx.top(p)==true end
    local function issuer(p) return top(p) or ctx.canRole(p,'certificate_issuer')==true end
    local function topAccess(p) if not top(p) then ctx.fail('Kun øverste politirang kan ændre certifikatskabeloner.') end end
    local function issueAccess(p) if not issuer(p) then ctx.fail('Du har ikke tilladelse til at udstede certifikater.') end end
    local function current(src,p,permission)
        local now=ctx.authorized(src)
        if tostring(now.id)~=tostring(p.id) or now.group~=p.group then ctx.fail('Din tabletadgang har ændret sig.') end
        if permission then permission(now) end
        return now
    end
    local function clean(d)
        local validity=(d.validity_days==nil or d.validity_days=='') and 0 or tonumber(d.validity_days)
        if not validity or validity%1~=0 or validity<0 or validity>3650 then ctx.fail('Vælg en gyldighed på 0 til 3650 dage.') end
        if not THEMES[d.theme] or not BADGES[d.badge] then ctx.fail('Vælg et gyldigt design og emblem.') end
        return {title=ctx.requireText(d.title,120),subtitle=ctx.text(d.subtitle,150),body=ctx.requireText(d.body,1250),
            theme=d.theme,badge=d.badge,validity_days=validity}
    end
    local function template(p,id)
        local n=numberId(id)
        if not n then ctx.fail('Vælg en skabelon.') end
        local row=MySQL.single.await('SELECT * FROM police_tablet_cert_templates WHERE id=? AND group_name=?',{n,p.group})
        if not row then ctx.fail('Skabelonen blev ikke fundet.') end
        return row
    end
    local function publicRow(r)
        local out={}
        for _,k in ipairs({'id','template_id','holder_id','holder_name','issuer_name','note','issued_epoch','expires_epoch','revoked_epoch','revoke_reason'}) do out[k]=r[k] end
        local design=ctx.decode(r.design)
        out.design=type(design)=='table' and design or {}
        return out
    end
    local function holder(id)
        local rows=Bridge.people(id) or {}
        for _,r in ipairs(rows) do
            if tostring(r.id)==id and type(r.name)=='string' and r.name:find('%S') then return r.name end
        end
    end
    local function legacy(id,group)
        local ret={}
        local rows=MySQL.query.await("SELECT id,title,payload FROM police_tablet_documents WHERE group_name=? AND kind='certificate' AND status<>'deleted' ORDER BY id DESC LIMIT 300",{group}) or {}
        for _,r in ipairs(rows) do
            local d=ctx.decode(r.payload)
            if type(d)=='table' and tostring(d.person)==id then
                ret[#ret+1]={legacy=true,id=r.id,title=r.title,body=d.description,expires=d.expires,issuer=d.authorName}
            end
        end
        return ret
    end
    handlers.certList=function(src,d)
        local p=ctx.authorized(src)
        local id=d.person and ctx.requireText(d.person,100) or tostring(p.id)
        local rows=MySQL.query.await('SELECT * FROM police_tablet_cert_awards WHERE group_name=? AND holder_id=? ORDER BY id DESC LIMIT 80',{p.group,id}) or {}
        local awards={}
        for _,r in ipairs(rows) do awards[#awards+1]=publicRow(r) end
        local previous=legacy(id,p.group)
        local catalog=PoliceCertificates.catalog(p.group)
        local mayEdit=top(p)
        local templates=mayEdit and (MySQL.query.await('SELECT * FROM police_tablet_cert_templates WHERE group_name=? ORDER BY active DESC,title,id LIMIT 100',{p.group}) or {}) or {}
        local mayIssue=issuer(p)
        current(src,p,mayEdit and topAccess or (mayIssue and issueAccess or nil))
        return {awards=awards,legacy=previous,catalog=catalog,templates=templates,canEdit=mayEdit,canIssue=mayIssue,holder=id}
    end
    handlers.certPeople=function(src,d)
        local p=ctx.authorized(src);ctx.rate(src,'cert_people',12,30)
        local q=ctx.text(d.query,100)
        if #q<2 then return {} end
        local found=Bridge.people(q) or {}
        current(src,p)
        local people={}
        for _,r in ipairs(found) do
            if r.id and r.name then people[#people+1]={id=tostring(r.id),name=ctx.text(r.name,140)} end
            if #people==25 then break end
        end
        return people
    end
    handlers.certSearch=function(src,d)
        local p=ctx.authorized(src);ctx.rate(src,'cert_search',20,30)
        local q=ctx.text(d.query,100)
        local id=numberId(d.template)
        local rows
        if id then
            rows=MySQL.query.await("SELECT * FROM police_tablet_cert_awards WHERE group_name=? AND template_id=? AND revoked_epoch=0 AND (expires_epoch=0 OR expires_epoch>?) AND (holder_name LIKE ? OR holder_id LIKE ?) ORDER BY holder_name,id DESC LIMIT 80",
                {p.group,id,os.time(),'%'..q..'%','%'..q..'%'})
        elseif #q>=2 then
            rows=MySQL.query.await("SELECT a.* FROM police_tablet_cert_awards a LEFT JOIN police_tablet_cert_templates t ON a.template_id=t.id AND a.group_name=t.group_name WHERE a.group_name=? AND a.revoked_epoch=0 AND (a.expires_epoch=0 OR a.expires_epoch>?) AND (a.holder_name LIKE ? OR a.holder_id LIKE ? OR t.title LIKE ?) ORDER BY a.holder_name,a.id DESC LIMIT 80",
                {p.group,os.time(),'%'..q..'%','%'..q..'%','%'..q..'%'})
        else return {} end
        current(src,p)
        local ret={};for _,r in ipairs(rows or {}) do ret[#ret+1]=publicRow(r) end
        return ret
    end
    handlers.certTemplateSave=function(src,d)
        local p=ctx.authorized(src);topAccess(p);ctx.rate(src,'cert_write',12,45)
        local v=clean(d)
        if d.id then
            local r=template(p,d.id)
            if tonumber(d.revision)~=tonumber(r.revision) then ctx.fail('Skabelonen er ændret. Genåbn den først.') end
            current(src,p,topAccess)
            local n=MySQL.update.await('UPDATE police_tablet_cert_templates SET title=?,subtitle=?,body=?,theme=?,badge=?,validity_days=?,revision=revision+1 WHERE id=? AND group_name=? AND revision=?',
                {v.title,v.subtitle,v.body,v.theme,v.badge,v.validity_days,r.id,p.group,r.revision})
            if n~=1 then ctx.fail('Skabelonen er ændret. Genåbn den først.') end
            return {id=r.id}
        end
        return {id=MySQL.insert.await('INSERT INTO police_tablet_cert_templates (group_name,title,subtitle,body,theme,badge,validity_days,created_by) VALUES (?,?,?,?,?,?,?,?)',
            {p.group,v.title,v.subtitle,v.body,v.theme,v.badge,v.validity_days,tostring(p.id)})}
    end
    handlers.certTemplateState=function(src,d)
        local p=ctx.authorized(src);topAccess(p);ctx.rate(src,'cert_write',12,45)
        if type(d.active)~='boolean' then ctx.fail('Vælg om skabelonen skal være aktiv.') end
        local r=template(p,d.id)
        if tonumber(d.revision)~=tonumber(r.revision) then ctx.fail('Skabelonen er ændret. Genåbn den først.') end
        current(src,p,topAccess)
        local n=MySQL.update.await('UPDATE police_tablet_cert_templates SET active=?,revision=revision+1 WHERE id=? AND group_name=? AND revision=?',
            {d.active and 1 or 0,r.id,p.group,r.revision})
        if n~=1 then ctx.fail('Skabelonen er ændret. Genåbn den først.') end
        return true
    end
    handlers.certIssue=function(src,d)
        local p=ctx.authorized(src);issueAccess(p);ctx.rate(src,'cert_write',12,45)
        local id=ctx.requireText(d.holder,100)
        local name=(id==tostring(p.id) and p.name) or holder(id)
        if not name then ctx.fail('Karakter-id findes ikke. Brug det præcise id fra personregisteret.') end
        local r=template(p,d.template)
        if not isOn(r.active) then ctx.fail('Skabelonen er arkiveret.') end
        local v={title=r.title,subtitle=r.subtitle,body=r.body,theme=r.theme,badge=r.badge}
        local now,days=os.time(),tonumber(r.validity_days) or 0
        local latest=current(src,p,issueAccess)
        return {id=MySQL.insert.await('INSERT INTO police_tablet_cert_awards (group_name,template_id,holder_id,holder_name,issuer_name,issuer_id,design,note,issued_epoch,expires_epoch) VALUES (?,?,?,?,?,?,?,?,?,?)',
            {p.group,r.id,id,ctx.text(name,140),ctx.text(latest.name,140),tostring(latest.id),json.encode(v),ctx.text(d.note,350),now,days>0 and now+days*86400 or 0})}
    end
    handlers.certRevoke=function(src,d)
        local p=ctx.authorized(src);issueAccess(p);ctx.rate(src,'cert_write',12,45)
        local id=numberId(d.id);if not id then ctx.fail('Vælg et certifikat.') end
        local reason=ctx.requireText(d.reason,350)
        local n=MySQL.update.await('UPDATE police_tablet_cert_awards SET revoked_epoch=?,revoked_by=?,revoke_reason=? WHERE id=? AND group_name=? AND revoked_epoch=0',
            {os.time(),tostring(p.id),reason,id,p.group})
        if n~=1 then ctx.fail('Certifikatet findes ikke eller er allerede tilbagekaldt.') end
        return true
    end
end
