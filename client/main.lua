-- AM · MDT-klientkode
local visible, pending, sequence, tablet, cam, viewing, radar, authenticated = false, {}, 0, nil, nil, false, false, false
local blips={}
local screen,openTicket=nil,0
local lastAlert,lastMeasurement
local cameraName
local function notify(msg)
    BeginTextCommandThefeedPost('STRING'); AddTextComponentSubstringPlayerName(tostring(msg)); EndTextCommandThefeedPostTicker(false,false)
end
local function rpc(action,data,cb)
    sequence=sequence+1; local id=sequence; pending[id]=cb
    TriggerServerEvent('police_tablet:request',id,action,data or {})
    SetTimeout(action=='evidence' and 45000 or 15000,function() if pending[id] then local fn=pending[id]; pending[id]=nil; fn({ok=false,error='Serveren svarede ikke. Kontrollér at MDT-resourcen og oxmysql kører.'}) end end)
end
RegisterNetEvent('police_tablet:response',function(id,result) local cb=pending[id]; if cb then pending[id]=nil; cb(result) end end)

-- The unread flag is durable; show acceptance notices after the character loads.
local careerJoin,careerChecked,careerBusy=1,0,false
local careerSeen={}
local function careerReset()
    careerJoin=careerJoin+1;careerSeen={}
end
for _,event in ipairs({'esx:playerLoaded','esx:onPlayerLogout','QBCore:Client:OnPlayerLoaded','QBCore:Client:OnPlayerUnload','qbx_core:client:playerLoggedOut'}) do
    RegisterNetEvent(event,careerReset)
end
CreateThread(function()
    while true do
        Wait(5000)
        if careerChecked~=careerJoin and not careerBusy and NetworkIsPlayerActive(PlayerId()) then
            local join=careerJoin;careerBusy=true
            rpc('careerInbox',{},function(reply)
                careerBusy=false
                if join~=careerJoin or not reply.ok then return end
                local list=reply.data.items or {}
                local remaining=#list;local all=true
                if remaining==0 then careerChecked=join;return end
                for _,item in ipairs(list) do
                    local id=item.id
                    if not careerSeen[id] then
                        careerSeen[id]=true
                        notify(('Din ansøgning er godkendt: %s'):format(item.title or 'Se polititabletten'))
                    end
                    rpc('careerInboxAck',{id=id,character=reply.data.character},function(ack)
                        remaining=remaining-1
                        if not ack.ok or ack.data~=true then all=false end
                        if remaining==0 and all and #list<20 and join==careerJoin then careerChecked=join end
                    end)
                end
            end)
        end
    end
end)
local function clearTablet()
    if tablet then DeleteEntity(tablet); tablet=nil end
    ClearPedSecondaryTask(PlayerPedId())
end
local function showTabletProp()
    local ticket=openTicket
    CreateThread(function()
        local dict='amb@world_human_seat_wall_tablet@female@base'; RequestAnimDict(dict)
        local untilTime=GetGameTimer()+3000; while not HasAnimDictLoaded(dict) and GetGameTimer()<untilTime do Wait(20) end
        if not visible or screen~='mdt' or ticket~=openTicket then return end
        if HasAnimDictLoaded(dict) then TaskPlayAnim(PlayerPedId(),dict,'base',3.0,3.0,-1,49,0,false,false,false) end
        local model=joaat('prop_cs_tablet'); RequestModel(model); untilTime=GetGameTimer()+3000
        while not HasModelLoaded(model) and GetGameTimer()<untilTime do Wait(20) end
        if visible and screen=='mdt' and ticket==openTicket and HasModelLoaded(model) then
            tablet=CreateObject(model,GetEntityCoords(PlayerPedId()),false,false,false)
            AttachEntityToEntity(tablet,PlayerPedId(),GetPedBoneIndex(PlayerPedId(),28422),0.0,0.0,0.03,0.0,0.0,0.0,true,true,false,true,1,true)
            SetModelAsNoLongerNeeded(model)
        end
    end)
end
local function close()
    PoliceLookClient.clear()
    openTicket=openTicket+1; screen=nil; visible=false; SetNuiFocus(false,false); SendNUIMessage({type='close'}); clearTablet()
end
local function stopCamera()
    if cam then RenderScriptCams(false,false,0,true,true); DestroyCam(cam,false); cam=nil end
    PoliceLookClient.clear(); ClearFocus(); viewing=false; SendNUIMessage({type='cameraOverlay',name=false})
end
local function resumeTablet()
    if not authenticated then return end
    screen='mdt'; visible=true; SetNuiFocus(true,true); SendNUIMessage({type='resume'}); showTabletProp()
end
local function showScreen(mode,silent)
    if visible and (screen==mode or (mode=='mdt' and screen=='school')) then close(); return end
    if viewing then stopCamera() end
    if visible then close() end
    openTicket=openTicket+1; local ticket=openTicket
    rpc(mode=='mdt' and 'bootstrap' or 'schoolSelf',{},function(r)
        if ticket~=openTicket then return end
        if not r.ok then
            if not silent then notify(r.error) end
            return
        end
        if mode=='mdt' and r.data.schoolOnly then
            authenticated=false; screen='school';visible=true;SetNuiFocus(true,true)
            SendNUIMessage({type='forceLogout'}); SendNUIMessage({type='schoolOpen',data=r.data.schoolOnly})
            return
        end
        if mode=='mdt' then authenticated=true end
        screen=mode; visible=true; SetNuiFocus(true,true)
        if mode=='school' then SendNUIMessage({type='forceLogout'}) end
        SendNUIMessage({type=mode=='mdt' and 'open' or 'schoolOpen',data=r.data})
        if mode=='mdt' then showTabletProp() end
    end)
end
RegisterCommand(Config.School.command,function() showScreen('school') end,false)
RegisterNUICallback('schoolOpen',function(_,cb) showScreen('school'); cb({ok=true}) end)
for _,event in ipairs({'esx:setJob','QBCore:Client:OnJobUpdate','qbx_core:client:onJobUpdate'}) do
    RegisterNetEvent(event,function()
        if visible then SendNUIMessage({type='schoolRoleChanged'}) end
    end)
end
for _,event in ipairs({'esx:onPlayerLogout','QBCore:Client:OnPlayerUnload','qbx_core:client:playerLoggedOut'}) do
    RegisterNetEvent(event,function()
        if visible or viewing or authenticated then
            authenticated=false;close();stopCamera();SendNUIMessage({type='forceLogout'})
            radar=false;lastAlert=nil;SendNUIMessage({type='radar',data=false})
            for _,b in pairs(blips) do RemoveBlip(b) end;blips={}
        end
    end)
end
RegisterCommand(Config.Command,function() showScreen('mdt',false) end,false)
local keyCommand='police_tablet_open_key'
RegisterCommand(keyCommand,function() showScreen('mdt',true) end,false)
if Config.Key and Config.Key~='' then
    RegisterKeyMapping(keyCommand,'Åbn politi-tablet','keyboard',Config.Key)
end
RegisterNUICallback('close',function(_,cb) close(); cb({ok=true}) end)
RegisterNUICallback('request',function(d,cb)
    if type(d)~='table' or type(d.action)~='string' or not visible then cb({ok=false,error='Tabletten er lukket.'}); return end
    local school=d.action:sub(1,6)=='school'
    if screen=='school' and not school then cb({ok=false,error='Handlingen er ikke tilgængelig her.'}); return end
    local ticket=openTicket
    rpc(d.action,d.data or {},function(result)
        if ticket~=openTicket then cb({ok=false,error='Skærmen er lukket.'}); return end
        if result.ok and d.action=='camera' then
            local c=result.data; close(); viewing=true; cameraName=c.name
            SetFocusPosAndVel(c.x,c.y,c.z,0.0,0.0,0.0)
            cam=CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA',c.x,c.y,c.z,c.rotX or -20.0,0.0,c.rotZ or 0.0,65.0,false,2)
            SetCamActive(cam,true); RenderScriptCams(true,false,0,true,true)
            SendNUIMessage({type='cameraOverlay',name=c.name})
        elseif result.ok and d.action=='bodycam' then
            local player=GetPlayerFromServerId(result.data.source)
            local ped=player~=-1 and GetPlayerPed(player) or 0
            if ped==0 or #(GetEntityCoords(ped)-GetEntityCoords(PlayerPedId()))>Config.CameraMaxDistance then cb({ok=false,error='Enheden er uden for streamingafstand.'}); return end
            close(); viewing=true; cameraName='Bodycam · '..result.data.name; cam=CreateCam('DEFAULT_SCRIPTED_CAMERA',true)
            AttachCamToPedBone(cam,ped,31086,0.15,0.0,0.05,true)
            SetCamRot(cam,0.0,0.0,GetEntityHeading(ped),2); SetCamFov(cam,75.0)
            RenderScriptCams(true,false,0,true,true); SendNUIMessage({type='cameraOverlay',name='Bodycam · '..result.data.name})
            CreateThread(function() while viewing and DoesEntityExist(ped) do if cam then SetCamRot(cam,0.0,0.0,GetEntityHeading(ped),2) end; Wait(150) end end)
        elseif result.ok and d.action=='logout' then
            authenticated=false; close(); SendNUIMessage({type='forceLogout'})
            for _,b in pairs(blips) do RemoveBlip(b) end; blips={}
        end
        cb(result)
    end)
end)
RegisterNUICallback('gps',function(d,cb)
    local x,y=tonumber(d.x),tonumber(d.y)
    if x and y and x==x and y==y and math.abs(x)<20000 and math.abs(y)<20000 then SetNewWaypoint(x+0.0,y+0.0); cb({ok=true}) else cb({ok=false,error='Ugyldige koordinater.'}) end
end)
RegisterNUICallback('vehicleNames',function(d,cb)
    local out={}; for _,model in ipairs(d.models or {}) do local hash=tonumber(model) or joaat(tostring(model)); local label=GetDisplayNameFromVehicleModel(hash); local name=GetLabelText(label); out[tostring(model)]=name~='NULL' and name or label end; cb({ok=true,data=out})
end)
RegisterNUICallback('characterPortrait',function(d,cb)
    if not visible or screen~='mdt' or not authenticated then cb({ok=false});return end
    local ticket=openTicket
    local job=PoliceLookClient.begin()
    rpc('personLook',{id=d and d.id},function(r)
        if ticket~=openTicket or not r.ok or not r.data then cb({ok=false});return end
        if d.full==true then
            local ok,ped=PoliceLookClient.full(r.data,job)
            if not ok or ticket~=openTicket then cb({ok=false});return end
            -- Do not clear the clone that the scripted camera is about to frame.
            openTicket=openTicket+1;screen=nil;visible=false;SetNuiFocus(false,false);SendNUIMessage({type='close'});clearTablet()
            viewing=true; cameraName='Gemt karaktermodel'
            local c=GetOffsetFromEntityInWorldCoords(ped,0.0,2.4,0.55)
            local target=GetEntityCoords(ped)
            cam=CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA',c.x,c.y,c.z,0.0,0.0,0.0,41.0,false,2)
            PointCamAtCoord(cam,target.x,target.y,target.z+0.12)
            SetCamActive(cam,true);RenderScriptCams(true,false,0,true,true)
            SendNUIMessage({type='cameraOverlay',name=cameraName})
            cb({ok=true});return
        end
        local txd=PoliceLookClient.headshot(r.data,job)
        cb(txd and {ok=true,data=txd} or {ok=false})
    end)
end)
RegisterNUICallback('releaseCharacterPortrait',function(_,cb)
    if visible and not viewing then PoliceLookClient.clear() end
    cb({ok=true})
end)
PoliceLookClient.track(rpc)
RegisterNetEvent('police_tablet:sync',function(data) if not authenticated then return end; SendNUIMessage({type='sync',data=data}) end)
RegisterNetEvent('police_tablet:units',function(data)
    SendNUIMessage({type='units',data=data}); local seen={}; local list=type(data)=='table' and data.units or data
    for _,u in ipairs(list or {}) do if u.coords then
        seen[u.id]=true; local b=blips[u.id]
        if not b then b=AddBlipForCoord(u.coords.x,u.coords.y,u.coords.z); SetBlipSprite(b,1); SetBlipColour(b,2); SetBlipScale(b,0.7); SetBlipAsShortRange(b,true); blips[u.id]=b end
        SetBlipCoords(b,u.coords.x,u.coords.y,u.coords.z)
        BeginTextCommandSetBlipName('STRING'); AddTextComponentString(u.name..' · '..u.status); EndTextCommandSetBlipName(b)
    end end
    for id,b in pairs(blips) do if not seen[id] then RemoveBlip(b); blips[id]=nil end end
end)
RegisterNetEvent('police_tablet:radio',function(channel)
    if GetResourceState(Config.Radio.resource)=='started' then
        local ok=pcall(function() exports[Config.Radio.resource]:setRadioChannel(channel) end)
        notify(ok and 'Radio · Kanal '..channel or 'Radiointegration mislykkedes.')
    else notify('pma-voice kører ikke. Kanal er gemt i dispatch.') end
end)
RegisterNetEvent('police_tablet:alert',function(d) lastAlert=d; d.keys=Config.DispatchKeys; SendNUIMessage({type='alert',data=d}) end)
RegisterCommand('mdtrespond',function()
    if not lastAlert then notify('Ingen aktuel hændelse.'); return end
    rpc('respond',{id=lastAlert.id},function(r) if r.ok then SetNewWaypoint(r.data.coords.x,r.data.coords.y); notify('Din enhed er tilknyttet hændelsen.'); else notify(r.error) end end)
end,false)
RegisterCommand('mdtgps',function() if lastAlert and lastAlert.coords then SetNewWaypoint(lastAlert.coords.x,lastAlert.coords.y) end end,false)
RegisterCommand('mdtradio',function() if lastAlert then rpc('radio',{channel=lastAlert.radio or 1},function(r) if not r.ok then notify(r.error) end end) end end,false)
RegisterKeyMapping('mdtrespond','Dispatch · Besvar seneste hændelse','keyboard',Config.DispatchKeys.respond)
RegisterKeyMapping('mdtgps','Dispatch · GPS til seneste hændelse','keyboard',Config.DispatchKeys.gps)
RegisterKeyMapping('mdtradio','Dispatch · Tilslut hændelsens radio','keyboard',Config.DispatchKeys.radio)
RegisterNetEvent('police_tablet:notification',notify)
RegisterNetEvent('police_tablet:close',function() authenticated=false; if screen~='school' then close() end; stopCamera(); SendNUIMessage({type='forceLogout'}); radar=false; lastAlert=nil; SendNUIMessage({type='radar',data=false}); for _,b in pairs(blips) do RemoveBlip(b) end; blips={} end)
local function logoutOnDeath()
    if authenticated then
        authenticated=false
        rpc('logout',{},function() end)
        SendNUIMessage({type='forceLogout'})
    end
    close(); stopCamera(); radar=false; lastAlert=nil
    SendNUIMessage({type='radar',data=false})
    for _,b in pairs(blips) do RemoveBlip(b) end; blips={}
end
local function externalAlert(d)
    if type(d)~='table' then return end
    TriggerServerEvent('police_tablet:automaticAlert','external',{title=d.message or d.title or d.dispatchMessage or 'Hændelse',location=d.street or ''})
end
-- Opt-in compatibility through documented client exports/events; coordinates are server-derived.
exports('AddDispatch',externalAlert)
RegisterNetEvent('police_tablet:ps-dispatch',externalAlert)
RegisterNetEvent('police_tablet:cd-dispatch',externalAlert)
RegisterCommand('mdtradar',function()
    rpc('refresh',{},function(r) if not r.ok then notify('Log ind på MDT før radar aktiveres.'); return end; radar=not radar; notify(radar and 'Radar aktiveret.' or 'Radar deaktiveret.'); if not radar then SendNUIMessage({type='radar',data=false}) end end)
end,false)
RegisterCommand('mdtreceipt',function()
    if not lastMeasurement or lastMeasurement.plate=='—' then notify('Ingen radarmåling at gemme.'); return end
    rpc('speedReceipt',lastMeasurement,function(r) notify(r.ok and 'Radarkvittering gemt i Rapporter · #'..r.data.id or r.error) end)
end,false)
RegisterCommand('mdtsnapshot',function()
    if not viewing then notify('Åbn et kamera eller bodycam først.'); return end
    if GetResourceState('screenshot-basic')~='started' then notify('Kamerabilleder kræver screenshot-basic.'); return end
    rpc('captureScreenshot',{camera=cameraName},function(r) notify(r.ok and 'Kamerabillede gemt i Rapporter · Bevis #'..r.data.id or r.error) end)
end,false)
RegisterKeyMapping('mdtsnapshot','Kamera · Gem bevisbillede','keyboard','F7')
CreateThread(function()
    local lastPlate,lastHit='',0
    while true do Wait(radar and 400 or 1200)
        if radar then
            local ped=PlayerPedId(); local vehicle=GetVehiclePedIsIn(ped,false)
            if vehicle~=0 then
                local origin=GetOffsetFromEntityInWorldCoords(vehicle,0.0,2.0,0.7); local target=GetOffsetFromEntityInWorldCoords(vehicle,0.0,85.0,0.7)
                local ray=StartShapeTestRay(origin.x,origin.y,origin.z,target.x,target.y,target.z,2,vehicle,7)
                Wait(20); local status,hit,_,_,entity=GetShapeTestResult(ray)
                local deadline=GetGameTimer()+300; while status==1 and GetGameTimer()<deadline do Wait(10); status,hit,_,_,entity=GetShapeTestResult(ray) end
                if hit==1 and entity~=0 and IsEntityAVehicle(entity) then
                    local plate=GetVehicleNumberPlateText(entity); local speed=math.floor(GetEntitySpeed(entity)*3.6+0.5)
                    lastMeasurement={plate=plate,speed=speed,model=GetDisplayNameFromVehicleModel(GetEntityModel(entity))}
                    SendNUIMessage({type='radar',data=lastMeasurement})
                    if plate~=lastPlate or GetGameTimer()-lastHit>15000 then
                        lastPlate=plate; lastHit=GetGameTimer(); rpc('plateHit',{plate=plate},function(r) if r.ok and r.data.hit then notify('EFTERLYST KØRETØJ · '..plate); SendNUIMessage({type='boloHit',data=plate}) end end)
                    end
                else SendNUIMessage({type='radar',data={plate='—',speed=0,model='Ingen måling'}}) end
            else SendNUIMessage({type='radar',data=false}) end
        end
    end
end)
CreateThread(function()
    local lastShot,deathHandled=0,false
    while true do Wait(150)
        if Config.AutoAlerts.shooting and IsPedShooting(PlayerPedId()) and GetGameTimer()-lastShot>Config.AutoAlerts.cooldownSeconds*1000 then
            lastShot=GetGameTimer(); local c=GetEntityCoords(PlayerPedId()); local street=GetStreetNameAtCoord(c.x,c.y,c.z)
            TriggerServerEvent('police_tablet:automaticAlert','shooting',{location=GetStreetNameFromHashKey(street)})
        end
        if IsEntityDead(PlayerPedId()) then
            if not deathHandled then
                deathHandled=true
                if authenticated or visible or viewing then logoutOnDeath() end
            end
        else deathHandled=false end
    end
end)
CreateThread(function()
    while true do Wait(viewing and 0 or 500)
        if viewing then
            DisableControlAction(0,24,true); DisableControlAction(0,25,true)
            if IsControlJustPressed(0,177) and not IsEntityDead(PlayerPedId()) then stopCamera(); resumeTablet() end
        end
    end
end)
AddEventHandler('onResourceStop',function(r)
    if r~=GetCurrentResourceName() then return end
    SetNuiFocus(false,false); clearTablet(); stopCamera(); for _,b in pairs(blips) do RemoveBlip(b) end
end)

