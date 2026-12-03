PoliceLookServer={}
local function bounded(v,lo,hi,integer)
    if type(v)~='number' or v~=v or v<lo or v>hi or (integer and v%1~=0) then return nil end
    return v
end
local function modelHash(v)
    local n=bounded(v,-2147483648,4294967295,true)
    return n and n%4294967296 or nil
end
local function sequence(raw,size,lo,hi,integer)
    if type(raw)~='table' then return nil end
    local out={}
    for i=1,size do
        out[i]=bounded(raw[i],lo,hi,integer)
        if out[i]==nil then return nil end
    end
    return out
end
local function variations(raw,size,prop)
    if type(raw)~='table' then return nil end
    local out={}
    for i=1,size do
        local v=raw[i]
        if type(v)~='table' then return nil end
        local drawable=bounded(v[1],prop and -1 or 0,65535,true)
        local texture=bounded(v[2],prop and -1 or 0,255,true)
        if drawable==nil or texture==nil then return nil end
        local row={drawable,texture}
        if type(v[3])=='string' and #v[3]<=80 and v[3]:match('^[%w_]*$') then
            local index=bounded(v[4],0,65535,true)
            if index then row[3],row[4]=v[3],index end
        end
        out[i]=row
    end
    return out
end
local function clean(raw)
    if type(raw)~='table' then return nil end
    local model=modelHash(raw.model); if not model or model==0 then return nil end
    local out={model=model,components=variations(raw.components,12,false),props=variations(raw.props,8,true)}
    if not out.components or not out.props then return nil end
    out.face=sequence(raw.face,20,-1,1,false)
    out.hair=sequence(raw.hair,2,0,255,true)
    out.eye=bounded(raw.eye,0,255,true)
    if type(raw.blend)=='table' then
        local blend={}
        for i=1,9 do
            blend[i]=bounded(raw.blend[i],0,i<=6 and 255 or 1,i<=6)
            if blend[i]==nil then break end
        end
        if #blend==9 then out.blend=blend end
    end
    out.overlays={}
    for i=1,13 do
        local r=type(raw.overlays)=='table' and raw.overlays[i]
        local row={}
        if type(r)=='table' then
            for j=1,5 do
                row[j]=bounded(r[j],0,j==5 and 1 or 255,j~=5)
                if row[j]==nil then break end
            end
        end
        out.overlays[i]=#row==5 and row or false
    end
    return out
end
function PoliceLookServer.summary(id)
    if not Config.CharacterLook.enabled then return false end
    return MySQL.single.await('SELECT updated_at FROM police_tablet_character_looks WHERE identifier=?',{id}) or false
end
function PoliceLookServer.install(handlers,ctx)
    local writes={}
    handlers.characterLookSave=function(src,d)
        if not Config.CharacterLook.enabled then return false end
        if writes[src] then return false end
        ctx.rate(src,'character_look',6,30)
        local p=Bridge.applicant(src)
        if not p or not p.id then return false end
        local identifier=tostring(p.id)
        if #identifier<1 or #identifier>100 then return false end
        local ped=GetPlayerPed(src)
        local appearance=clean(d.appearance)
        if not appearance or not ped or ped==0 or appearance.model~=modelHash(GetEntityModel(ped)) then return false end
        writes[src]=true
        local ok,err=pcall(function()
            MySQL.update.await('INSERT INTO police_tablet_character_looks (identifier,appearance) VALUES (?,?) ON DUPLICATE KEY UPDATE appearance=VALUES(appearance), updated_at=CURRENT_TIMESTAMP',
                {identifier,json.encode(appearance)})
        end)
        writes[src]=nil
        if not ok then error(err,0) end
        return true
    end
    handlers.personLook=function(src,d)
        ctx.authorized(src);ctx.rate(src,'character_preview',15,30)
        if not Config.CharacterLook.enabled then return false end
        local row=MySQL.single.await('SELECT appearance FROM police_tablet_character_looks WHERE identifier=?',{ctx.requireText(d.id,100)})
        return row and clean(ctx.decode(row.appearance)) or false
    end
end
