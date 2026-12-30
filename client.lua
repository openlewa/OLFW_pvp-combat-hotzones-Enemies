local spawned = {}
local helperPeds = {}
local activeZone = nil
local relationshipGroupHash = nil

local function now()
    return GetGameTimer()
end

local function clamp(value, minValue, maxValue)
    if value < minValue then return minValue end
    if value > maxValue then return maxValue end
    return value
end

local function toWeaponHash(name)
    if type(name) == 'number' then return name end
    return joaat(name)
end

-- Copied helper-unit utilities. This resource uses its own relationship group
-- so wanted-plus helpers stay separate.
local function ensureRelationshipGroup()
    if relationshipGroupHash then
        return relationshipGroupHash
    end

    local rel = AddRelationshipGroup('PVP_HOTZONE_ATTACKERS')
    if type(rel) == 'number' then
        relationshipGroupHash = rel
    else
        relationshipGroupHash = joaat('PVP_HOTZONE_ATTACKERS')
    end

    SetRelationshipBetweenGroups(5, relationshipGroupHash, `PLAYER`)
    SetRelationshipBetweenGroups(5, `PLAYER`, relationshipGroupHash)
    SetRelationshipBetweenGroups(0, relationshipGroupHash, relationshipGroupHash)
    return relationshipGroupHash
end

local function requestModel(inputModel)
    local candidates = {}
    if type(inputModel) == 'number' then
        candidates[1] = inputModel
    else
        local raw = tostring(inputModel)
        candidates[1] = joaat(raw)
        candidates[2] = joaat(string.lower(raw))
    end

    for i = 1, #candidates do
        local model = candidates[i]
        if IsModelInCdimage(model) then
            RequestModel(model)
            local timeout = now() + 7000
            while not HasModelLoaded(model) do
                if now() > timeout then
                    break
                end
                Wait(0)
            end
            if HasModelLoaded(model) then
                return model
            end
        end
    end

    return nil
end

local function sanitizePedForCombat(ped)
    if not DoesEntityExist(ped) then return end
    ClearPedTasksImmediately(ped)
    SetEntityDynamic(ped, true)
    SetEntityCollision(ped, true, true)
    SetPedCanRagdoll(ped, true)
    SetPedCanPlayAmbientAnims(ped, false)
    SetPedCanPlayAmbientBaseAnims(ped, false)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanEvasiveDive(ped, true)
end

local function configureCombatPed(ped, accuracyBoost)
    sanitizePedForCombat(ped)
    SetEntityAsMissionEntity(ped, true, true)
    SetPedRelationshipGroupHash(ped, ensureRelationshipGroup())
    SetPedAsEnemy(ped, true)
    SetPedArmour(ped, 50)
    SetPedAlertness(ped, 3)
    SetPedCombatAbility(ped, 2)
    SetPedCombatRange(ped, 2)
    SetPedCombatMovement(ped, 2)
    SetPedAccuracy(ped, clamp((accuracyBoost or 40), 25, 90))
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 46, true)
    SetPedDropsWeaponsWhenDead(ped, false)
    SetPedKeepTask(ped, true)
    helperPeds[ped] = true
end

local function equipWeapons(ped, weapons)
    RemoveAllPedWeapons(ped, true)
    for i = 1, #weapons do
        GiveWeaponToPed(ped, toWeaponHash(weapons[i]), 400, false, i == 1)
    end
end

local function taskPedAttackPlayer(ped)
    if not DoesEntityExist(ped) or IsEntityDead(ped) then return end
    TaskCombatPed(ped, PlayerPedId(), 0, 16)
end

local function zoneOrigin(zoneId)
    if GetResourceState('pvp-zones') == 'started' then
        local zone = exports['pvp-zones']:GetHotzoneById(zoneId)
        if zone and zone.coords then
            return zone.coords
        end
    end
    return GetEntityCoords(PlayerPedId())
end

local function clearEnemies()
    for i = 1, #spawned do
        if DoesEntityExist(spawned[i]) then
            helperPeds[spawned[i]] = nil
            DeleteEntity(spawned[i])
        end
    end
    spawned = {}
    activeZone = nil
end

local function spawnAttacker(origin, index, count, models, weapons, accuracy)
    local modelName = models[((index - 1) % #models) + 1]
    local model = requestModel(modelName)
    if not model then
        return
    end

    local angle = (index / count) * math.pi * 2
    local dist = (Config.SpawnRadius or 28.0) * (0.45 + (index % 4) * 0.15)
    local x = origin.x + math.cos(angle) * dist
    local y = origin.y + math.sin(angle) * dist
    local z = origin.z
    local found, groundZ = GetGroundZFor_3dCoord(x, y, z + 40.0, false)
    if found then
        z = groundZ
    end

    local ped = CreatePed(4, model, x, y, z, 0.0, true, true)
    if ped and ped ~= 0 then
        configureCombatPed(ped, accuracy)
        equipWeapons(ped, weapons)
        taskPedAttackPlayer(ped)
        spawned[#spawned + 1] = ped
    end
    SetModelAsNoLongerNeeded(model)
end

local function spawnGroup(zoneId)
    clearEnemies()
    activeZone = zoneId
    local origin = zoneOrigin(zoneId)
    local count = Config.EnemyCount or 15
    local merryCount = math.max(1, math.floor(count * 0.6))

    for i = 1, merryCount do
        spawnAttacker(origin, i, count, Config.MerryweatherModels, Config.MerryweatherWeapons, 45)
    end
    for i = merryCount + 1, count do
        spawnAttacker(origin, i, count, Config.HelperModels, Config.HelperWeapons, 50)
    end
end

CreateThread(function()
    while true do
        local zoneType = LocalPlayer.state.pvpZoneType
        local zoneId = LocalPlayer.state.pvpZoneId
        if zoneType == 'hot' and zoneId and zoneId ~= '' then
            if activeZone ~= zoneId then
                spawnGroup(zoneId)
            else
                for i = 1, #spawned do
                    local ped = spawned[i]
                    if helperPeds[ped] and DoesEntityExist(ped) and not IsEntityDead(ped) and not IsPedInCombat(ped, PlayerPedId()) then
                        taskPedAttackPlayer(ped)
                    end
                end
            end
        elseif activeZone then
            clearEnemies()
        end
        Wait(500)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        clearEnemies()
    end
end)

exports('GetEnemyCount', function()
    return Config.EnemyCount or 15
end)
