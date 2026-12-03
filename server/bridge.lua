Bridge = { name = Config.Framework }
local core, vrp
local function started(r) return GetResourceState(r) == 'started' end
function Bridge.init()
    if Bridge.name == 'auto' then
        Bridge.name = started('es_extended') and 'esx' or started('qbx_core') and 'qbox' or started('qb-core') and 'qb' or started(Config.VRP.resource) and 'vrp' or 'standalone'
    end
    if Bridge.name == 'esx' then core = exports.es_extended:getSharedObject()
    elseif Bridge.name == 'qb' then core = exports['qb-core']:GetCoreObject()
    elseif Bridge.name == 'vrp' then
        if not module then local utils=LoadResourceFile(Config.VRP.resource,'lib/utils.lua'); if utils then assert(load(utils,'@vrp/lib/utils.lua'))() end end
        local code = LoadResourceFile(Config.VRP.resource, 'lib/Proxy.lua')
        if not code then error('vRP Proxy.lua mangler. Vælg custom adapter til din vRP-fork.') end
        local proxy = module and module(Config.VRP.resource,'lib/Proxy') or assert(load(code, '@vrp/Proxy.lua'))()
        vrp = proxy.getInterface('vRP')
    end
end
local function vcall(fn, ...)
    if Config.VRP.tableArguments then return vrp[fn]({...}) end
    return vrp[fn](...)
end
local function qbPlayer(src)
    return Bridge.name == 'qbox' and exports.qbx_core:GetPlayer(src) or core.Functions.GetPlayer(src)
end
function Bridge.player(src)
    if Bridge.name == 'custom' then return Bridge.Custom.player(src) end
    if Bridge.name == 'esx' then
        local p = core.GetPlayerFromId(src); if not p then return end
        local j = p.getJob(); if not j then return end
        return { id = p.getIdentifier(), name = p.getName(), job = j.name, grade = tonumber(j.grade) or 0, rank = j.grade_label or j.label, gradeName = j.grade_name, duty = j.onDuty ~= false }
    elseif Bridge.name == 'qb' or Bridge.name == 'qbox' then
        local p = qbPlayer(src); if not p then return end
        local d = p.PlayerData; local j = d.job; if not j then return end
        return { id = d.citizenid, name = (d.charinfo.firstname or '') .. ' ' .. (d.charinfo.lastname or ''), job = j.name, grade = type(j.grade) == 'table' and j.grade.level or tonumber(j.grade) or 0, rank = type(j.grade) == 'table' and j.grade.name or j.label, gradeName = type(j.grade) == 'table' and j.grade.name or nil, duty = j.onduty ~= false }
    elseif Bridge.name == 'vrp' then
        local id = vcall('getUserId', src); if not id or not vcall('hasPermission', id, Config.VRP.permission) then return end
        return { id = tostring(id), name = GetPlayerName(src), job = Config.VRP.job, grade = vcall('hasPermission', id, Config.VRP.adminPermission) and 99 or 0, rank = 'Betjent', duty = true }
    else
        if not IsPlayerAceAllowed(src, Config.StandaloneAce) then return end
        local id = GetPlayerIdentifierByType(src, 'license'); if not id then return end
        return { id = id, name = GetPlayerName(src), job = 'police', grade = 0, rank = 'Betjent', duty = true }
    end
end
local function decode(v) local ok,d = pcall(json.decode, v or '{}'); return ok and d or {} end
-- Core schema fields only. No assumptions about optional skin/phone/SSN columns.
function Bridge.people(q)
    if Bridge.name == 'custom' then return Bridge.Custom.people(q) end
    local like = '%' .. q .. '%'
    if Bridge.name == 'esx' then
        return MySQL.query.await('SELECT identifier AS id, CONCAT(COALESCE(firstname,\'\'),\' \',COALESCE(lastname,\'\')) AS name, dateofbirth AS dob, sex FROM users WHERE identifier LIKE ? OR firstname LIKE ? OR lastname LIKE ? LIMIT 60', {like,like,like})
    elseif Bridge.name == 'qb' or Bridge.name == 'qbox' then
        local rows = MySQL.query.await('SELECT citizenid, charinfo FROM players WHERE citizenid LIKE ? OR charinfo LIKE ? LIMIT 60', {like,like})
        local out = {}; for _,r in ipairs(rows) do local c=decode(r.charinfo); out[#out+1]={id=r.citizenid,name=(c.firstname or '')..' '..(c.lastname or ''),dob=c.birthdate,phone=c.phone,sex=c.gender} end; return out
    else
        local out={}; for _,src in ipairs(GetPlayers()) do
            local id = Bridge.name == 'vrp' and vcall('getUserId',tonumber(src)) or GetPlayerIdentifierByType(src,'license')
            local n=GetPlayerName(src); if id and (n:lower():find(q:lower(),1,true) or tostring(id):find(q,1,true)) then out[#out+1]={id=tostring(id),name=n} end
        end; return out
    end
end
function Bridge.vehicles(q)
    if Bridge.name == 'custom' then return Bridge.Custom.vehicles(q) end
    local rows
    if Bridge.name == 'esx' then rows = MySQL.query.await('SELECT plate, owner, vehicle FROM owned_vehicles WHERE plate LIKE ? OR owner LIKE ? LIMIT 60', {'%'..q..'%','%'..q..'%'})
    elseif Bridge.name == 'qb' or Bridge.name == 'qbox' then rows = MySQL.query.await('SELECT plate, citizenid AS owner, vehicle FROM player_vehicles WHERE plate LIKE ? OR citizenid LIKE ? LIMIT 60', {'%'..q..'%','%'..q..'%'})
    else return {} end
    for _,r in ipairs(rows) do
        local props=decode(r.vehicle); r.model=type(props)=='table' and props.model or r.vehicle
        if not r.model then r.model=r.vehicle end; r.vehicle=nil
    end
    return rows
end
function Bridge.employees()
    if Bridge.name == 'custom' then return Bridge.Custom.employees() end
    local out = {}; for _,src in ipairs(GetPlayers()) do local p=Bridge.player(tonumber(src)); if p and Config.Jobs[p.job] then p.source=tonumber(src); out[#out+1]=p end end
    return out
end
function Bridge.setGrade(src, grade)
    if Bridge.name == 'custom' then return Bridge.Custom.setGrade(src,grade) end
    if Bridge.name == 'esx' then
        local p=core.GetPlayerFromId(src); if not p then return false end
        local j=p.getJob(); local jobs=core.GetJobs(); if not jobs[j.name] or not jobs[j.name].grades[tostring(grade)] then return false end
        p.setJob(j.name,grade); return true
    elseif Bridge.name == 'qb' or Bridge.name == 'qbox' then
        local p=qbPlayer(src); if not p then return false end
        return p.Functions.SetJob(p.PlayerData.job.name,grade) ~= false
    end
    return false
end
function Bridge.hire(src,job,grade)
    if Bridge.name=='custom' then return Bridge.Custom.hire(src,job,grade) end
    if Bridge.name=='esx' then
        local p=core.GetPlayerFromId(src); local jobs=core.GetJobs()
        if not p or not jobs[job] or not jobs[job].grades[tostring(grade)] then return false end
        p.setJob(job,grade); return true
    elseif Bridge.name=='qb' or Bridge.name=='qbox' then
        local p=qbPlayer(src); if not p then return false end
        return p.Functions.SetJob(job,grade)~=false
    end
    return false
end
-- custom: implement these hooks for other frameworks or alternate schemas.
Bridge.Custom = {
    player = function(src) return nil end,
    people = function(query) return {} end,
    vehicles = function(query) return {} end,
    employees = function() return {} end,
    setGrade = function(src,grade) return false end,
    hire = function(src,job,grade) return false end
}


-- Read the framework character without granting any MDT role.
function Bridge.applicant(src)
    if Bridge.name=='vrp' then
        local id=vcall('getUserId',src)
        if id then return {id=tostring(id),name=GetPlayerName(src)} end
    elseif Bridge.name=='standalone' then
        local id=GetPlayerIdentifierByType(src,'license')
        if id then return {id=id,name=GetPlayerName(src)} end
    else return Bridge.player(src) end
end
