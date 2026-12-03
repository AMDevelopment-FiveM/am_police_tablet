Config = {}
Config.Framework = 'auto' -- auto, esx, qb, qbox, vrp, standalone, custom
Config.Command = 'mdt'
Config.Key = 'INSERT'
Config.RequireDuty = false
Config.AdminAce = 'police_tablet.admin'
Config.StandaloneAce = 'police_tablet.use'
Config.Title = 'POLITI'
-- Kun faktiske politijobs. Behold gruppen for at bevare eksisterende MDT-data.
Config.Jobs = {
    police = { group = 'beredskab', adminGrade = 4, label = 'Politi' }
}
Config.School = {
    command = 'politiskole',
    group = 'beredskab',
    studentJobs = { politielev=true, policecadet=true },
    -- Sæt et aktivt skabelon-id for at erstatte det indbyggede skolecertifikat.
    examCertificateTemplate = nil,
    -- Brug et internt rangnavn eller tilføj et konkret tal, hvis elev er en grad på politijobbet.
    studentGrades = { police={ elev=true, politielev=true, kadet=true, cadet=true } },
    modules = {
        {id='theory', label='Teori og procedurer'},
        {id='radio', label='Radio og dispatch'},
        {id='driving', label='Kørsel og færdselskontrol'},
        {id='patrol', label='Vejledt patrulje'}
    }
}
-- vRP 0.5/1.x Proxy-API. Andre forks kan bruge Custom-adapteren i server/bridge.lua.
Config.VRP = { resource = 'vrp', permission = 'police.mdt', adminPermission = 'police.mdt.admin', job = 'police', tableArguments = true }
Config.Radio = { resource = 'pma-voice', channels = { 1, 2, 3, 4, 5, 10 } }
Config.AutoAlerts = { shooting = true, cooldownSeconds = 45 }
Config.UnitUpdateSeconds = 4
Config.DispatchKeys = { respond = 'F9', gps = 'F10', radio = 'F11' }
Config.CameraMaxDistance = 350 -- afstand hvor enhedens bodycam kan streames
Config.Cameras = {
    { id = 'mrpd', name = 'Mission Row · Indgang', x = 438.1, y = -978.8, z = 35.5, rotX = -22.0, rotZ = 215.0 },
    { id = 'legion', name = 'Legion Square', x = 205.8, y = -920.6, z = 40.0, rotX = -25.0, rotZ = 120.0 },
    { id = 'vespucci', name = 'Vespucci · Politistation', x = -1097.5, y = -830.6, z = 25.0, rotX = -20.0, rotZ = 35.0 }
}
-- Kortfliser med GTA-world-kalibrering. Justeres her ved custom map.
Config.Map = { useLocalArtwork = false, originX = 3753.6, originY = 5529.6, scale = 0.66304, scaleY = 0.656, size = 8192 }


Config.CharacterLook = { enabled=true, intervalSeconds=5 }

-- Højeste framework-trin der må konfigurere MDT's karrierefunktioner.
-- Angiv serverens faktiske øverste grad her. ACE giver ikke adgang til denne rolle.
Config.Career = {
    topGrades = { police=4 },
    baseRoles = {
        {id='trainer',title='Træner'},
        {id='certificate_issuer',title='Certifikatudsteder'},
        {id='mc_lead',title='MC-ansvarlig'},
        {id='recruiter',title='Rekrutteringsansvarlig'}
    }
}
