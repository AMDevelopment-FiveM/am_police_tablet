PoliceLookClient={}
local generation,clone,mug=0
local function destroyClone()
    if clone and DoesEntityExist(clone) then DeleteEntity(clone) end
    clone=nil
end
function PoliceLookClient.clear()
    generation=generation+1
    if mug then UnregisterPedheadshot(mug);mug=nil end
    destroyClone()
end
function PoliceLookClient.begin()
    PoliceLookClient.clear();return generation
end
local function within(x,lo,hi)
    x=tonumber(x)
    return x and x==x and math.max(lo,math.min(hi,x)) or nil
end
local function rounded(x,lo,hi)
    local n=within(x,lo,hi)
    return n and math.floor(n*1000+0.5)/1000 or nil
end
local function optional(fn,...)
    if type(fn)~='function' then return nil end
    local ok,a,b,c,d,e,f=pcall(fn,...)
    if ok then return a,b,c,d,e,f end
end
local function blendData(ped)
    local function int() return Citizen.PointerValueIntInitialized(0) end
    local function float() return Citizen.PointerValueFloatInitialized(0) end
    local ok,a,b,c,d,e,f,g,h,i=pcall(function()
        return Citizen.InvokeNative(0x2746BD9D88C5C5D0,ped,int(),int(),int(),int(),int(),int(),float(),float(),float())
    end)
    if not ok then return nil end
    local blend={a,b,c,d,e,f,rounded(g,0,1),rounded(h,0,1),rounded(i,0,1)}
    for j=1,9 do if type(blend[j])~='number' then return nil end end
    return blend
end
local function snapshot(ped)
    local model=GetEntityModel(ped)
    local result={model=model,components={},props={}}
    for i=0,11 do
        local row={GetPedDrawableVariation(ped,i),GetPedTextureVariation(ped,i)}
        local name=optional(GetPedDrawableVariationCollectionName,ped,i)
        local index=optional(GetPedDrawableVariationCollectionLocalIndex,ped,i)
        if name and index and index>=0 then row[3],row[4]=name,index end
        result.components[i+1]=row
    end
    for i=0,7 do
        local drawable=GetPedPropIndex(ped,i)
        local row={drawable,drawable<0 and 0 or GetPedPropTextureIndex(ped,i)}
        if drawable>=0 then
            local name=optional(GetPedPropCollectionName,ped,i)
            local index=optional(GetPedPropCollectionLocalIndex,ped,i)
            if name and index and index>=0 then row[3],row[4]=name,index end
        end
        result.props[i+1]=row
    end
    if model%4294967296==joaat('mp_m_freemode_01')%4294967296 or model%4294967296==joaat('mp_f_freemode_01')%4294967296 then
        result.blend=blendData(ped)
        result.eye=optional(GetPedEyeColor,ped)
        local c,h=optional(GetPedHairColor,ped),optional(GetPedHairHighlightColor,ped)
        if c and h then result.hair={c,h} end
        if type(GetPedFaceFeature)=='function' then
            result.face={}
            for i=0,19 do result.face[i+1]=rounded(optional(GetPedFaceFeature,ped,i),-1,1) or 0 end
        end
        result.overlays={}
        for i=0,12 do
            local valid,style,colorType,c1,c2,opacity=optional(GetPedHeadOverlayData,ped,i)
            result.overlays[i+1]=valid and style and {style,colorType or 0,c1 or 0,c2 or 0,rounded(opacity,0,1) or 0} or false
        end
    end
    return result
end
function PoliceLookClient.track(rpc)
    if not Config.CharacterLook.enabled then return end
    local last,stable,trackedPed=nil,nil,nil
    local request,session=0,0
    local sending=false
    local function reset()
        session=session+1;last,stable,trackedPed=nil,nil,nil
    end
    AddEventHandler('playerSpawned',reset)
    for _,event in ipairs({'esx:playerLoaded','esx:onPlayerLogout','QBCore:Client:OnPlayerLoaded','QBCore:Client:OnPlayerUnload','qbx_core:client:playerLoggedOut'}) do
        RegisterNetEvent(event,reset)
    end
    CreateThread(function()
        while true do
            Wait(math.max(3,Config.CharacterLook.intervalSeconds or 5)*1000)
            local ped=PlayerPedId()
            if NetworkIsPlayerActive(PlayerId()) and ped~=0 and DoesEntityExist(ped) and not IsEntityDead(ped) then
                if ped~=trackedPed then reset();trackedPed=ped end
                local ok,a=pcall(snapshot,ped)
                if ok and a and a.model~=0 then
                    local packed=json.encode(a)
                    if packed==stable and packed~=last and not sending then
                        sending=true;request=request+1
                        local ticket,character=request,session
                        rpc('characterLookSave',{appearance=a},function(r)
                            if ticket~=request then return end
                            sending=false
                            if r.ok and r.data==true and character==session then last=packed end
                        end)
                    end
                    stable=packed
                end
            else
                stable=nil
            end
        end
    end)
end
local function apply(ped,a)
    local b=a.blend
    if type(b)=='table' and #b==9 then SetPedHeadBlendData(ped,b[1],b[2],b[3],b[4],b[5],b[6],b[7]+0.0,b[8]+0.0,b[9]+0.0,false) end
    for i,v in ipairs(a.components) do
        if v[3] and type(IsPedCollectionComponentVariationValid)=='function' and IsPedCollectionComponentVariationValid(ped,i-1,v[3],v[4],v[2]) then
            SetPedCollectionComponentVariation(ped,i-1,v[3],v[4],v[2],0)
        elseif IsPedComponentVariationValid(ped,i-1,v[1],v[2]) then SetPedComponentVariation(ped,i-1,v[1],v[2],0) end
    end
    for i,v in ipairs(a.props) do
        if v[1]<0 then ClearPedProp(ped,i-1)
        elseif v[3] and type(GetNumberOfPedCollectionPropTextureVariations)=='function' and GetNumberOfPedCollectionPropTextureVariations(ped,i-1,v[3],v[4])>v[2] then
            SetPedCollectionPropIndex(ped,i-1,v[3],v[4],v[2],true)
        elseif v[1]<GetNumberOfPedPropDrawableVariations(ped,i-1) and v[2]<GetNumberOfPedPropTextureVariations(ped,i-1,v[1]) then
            SetPedPropIndex(ped,i-1,v[1],v[2],true)
        end
    end
    for i,v in ipairs(a.face or {}) do SetPedFaceFeature(ped,i-1,v+0.0) end
    for i,v in ipairs(a.overlays or {}) do
        if v then
            SetPedHeadOverlay(ped,i-1,v[1],v[5]+0.0)
            if v[1]~=255 and (v[2]==1 or v[2]==2) then SetPedHeadOverlayColor(ped,i-1,v[2],v[3],v[4]) end
        end
    end
    if a.eye then SetPedEyeColor(ped,a.eye) end
    if a.hair then SetPedHairColor(ped,a.hair[1],a.hair[2]) end
end
local function spawn(a,ticket,full)
    local model=tonumber(a.model)
    if generation~=ticket or not model or not IsModelInCdimage(model) or not IsModelAPed(model) then return nil end
    RequestModel(model)
    local expires=GetGameTimer()+4500
    while generation==ticket and not HasModelLoaded(model) and GetGameTimer()<expires do Wait(20) end
    if generation~=ticket or not HasModelLoaded(model) then SetModelAsNoLongerNeeded(model);return nil end
    local player=PlayerPedId()
    local pos=GetOffsetFromEntityInWorldCoords(player,0.0,full and 1.5 or 0.0,full and 0.0 or -20.0)
    local ped=CreatePed(4,model,pos.x,pos.y,pos.z,GetEntityHeading(player),false,false)
    SetModelAsNoLongerNeeded(model)
    if ped==0 or not DoesEntityExist(ped) then return nil end
    clone=ped
    SetEntityCollision(ped,false,false);FreezeEntityPosition(ped,true)
    SetEntityInvincible(ped,true);SetBlockingOfNonTemporaryEvents(ped,true)
    local ok=pcall(apply,ped,a)
    if not ok then destroyClone();return nil end
    return ped
end
function PoliceLookClient.headshot(a,ticket)
    local ped=spawn(a,ticket,false)
    if not ped then return nil end
    local id=RegisterPedheadshot(ped)
    if not id or id<0 then destroyClone();return nil end
    mug=id
    local expires=GetGameTimer()+4000
    while generation==ticket and GetGameTimer()<expires do
        if IsPedheadshotReady(id) and IsPedheadshotValid(id) then
            local txd=GetPedheadshotTxdString(id)
            destroyClone()
            if type(txd)=='string' and txd:match('^[%w_]+$') then return txd end
            PoliceLookClient.clear();return nil
        end
        Wait(20)
    end
    if generation==ticket then PoliceLookClient.clear() end
    return nil
end
function PoliceLookClient.full(a,ticket)
    local ped=spawn(a,ticket,true)
    return ped~=nil,ped
end
