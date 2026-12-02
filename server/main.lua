local config = require 'config'
local bridge = require 'bridge.init'
local grid = exports.sleepless_grid

---@class PropSystemServer
local propSystem = require 'server.modules.PropSystem'
local logEvent = 'sleepless_props'

assert(type(config.adminAce) == 'string' and config.adminAce ~= '', 'adminAce is required')
assert(type(config.command) == 'string' and config.command ~= '', 'command is required')
assert(type(config.lodDistance) == 'number', 'lodDistance must be a number')

local function getActorLabel(source)
    if type(source) ~= 'number' or source <= 0 then
        return 'System (0)'
    end

    return ('%s (%s)'):format(GetPlayerName(source) or 'Unknown', source)
end

local function logProps(source, message, ...)
    lib.logger(source or 0, logEvent, message, ...)
end

local function isAdmin(source)
    return type(source) == 'number'
        and source > 0
        and IsPlayerAceAllowed(source, ('command.%s'):format(config.command))
end

local function asVector(value)
    if type(value) == 'vector3' then return value end
    if type(value) ~= 'table' then return nil end
    if type(value.x) ~= 'number' or type(value.y) ~= 'number' or type(value.z) ~= 'number' then return nil end
    return vec3(value.x, value.y, value.z)
end

local function waitUntilLoaded()
    while not propSystem.loaded do
        Wait(50)
    end
end

local function playerBucket(playerId)
    local bucket = GetPlayerRoutingBucket(playerId)
    if type(bucket) ~= 'number' or bucket < 0 then
        return 0
    end

    return math.floor(bucket)
end

grid:RegisterCellHandler(function(playerId, cellId, bucket)
    if not propSystem.loaded then return end
    propSystem:syncCellToPlayer(playerId, cellId, bucket)
end)

RegisterNetEvent('sleepless_props:server:deletedProp', function(propData)
    if GetInvokingResource() then return end
    if not isAdmin(source) then
        logProps(source, ('%s attempted to delete prop without admin permission'):format(getActorLabel(source)))
        return
    end

    if type(propData) ~= 'table' then return end

    local deleted = propSystem:deleteSavedProp(propData.id)
    if not deleted then return end

    logProps(source, ('%s deleted prop %s'):format(getActorLabel(source), tostring(propData.id)),
        ('propId:%s'):format(tostring(propData.id)))
end)

RegisterNetEvent('sleepless_props:server:updatedProp', function(propData)
    if GetInvokingResource() then return end
    if not isAdmin(source) then
        logProps(source, ('%s attempted to update prop without admin permission'):format(getActorLabel(source)))
        return
    end

    if type(propData) ~= 'table' then return end

    local pos = asVector(propData.pos)
    local rot = asVector(propData.rot)
    if not pos or not rot then return end

    local moved = propSystem:moveSavedProp(propData.id, pos, rot)
    if not moved then return end

    logProps(source, ('%s updated prop %s'):format(getActorLabel(source), tostring(propData.id)),
        ('propId:%s'):format(tostring(propData.id)))
end)

RegisterNetEvent('sleepless_props:server:placedProp', function(propData)
    if GetInvokingResource() then return end
    if not isAdmin(source) then
        logProps(source, ('%s attempted to place prop without admin permission'):format(getActorLabel(source)))
        return
    end

    if type(propData) ~= 'table' or type(propData.model) ~= 'string' or propData.model == '' or #propData.model > 200 then return end

    propData.pos = asVector(propData.pos)
    propData.rot = asVector(propData.rot)
    if not propData.pos then return end

    local stored = propSystem:addNewProp(bridge.getCreatorId(source), propData, playerBucket(source))
    if not stored then return end

    logProps(source, ('%s placed new prop model %s in bucket %s'):format(getActorLabel(source), stored.model, stored.bucket),
        ('model:%s'):format(stored.model), ('bucket:%s'):format(stored.bucket))

    if config.debug then
        lib.print.info(('%s placed %s (%s)'):format(getActorLabel(source), stored.model, stored.id))
    end
end)

lib.callback.register('sleepless_props:server:requestedNearby', function(source)
    waitUntilLoaded()

    local bucket = playerBucket(source)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then
        return {}, bucket
    end

    local cellId = grid:getCellIdFromCoords(GetEntityCoords(ped))
    local cellX, cellY = grid:parseCellId(cellId)
    if not cellX or not cellY then
        return {}, bucket
    end

    local nearby = grid:getNearbyCells(cellX, cellY)
    local payload = {}

    for i = 1, #nearby do
        local nearbyCellId = nearby[i]
        local cellPayload = propSystem:payloadForCell(nearbyCellId, bucket)
        if cellPayload then
            payload[nearbyCellId] = cellPayload
        end
    end

    return payload, bucket
end)

lib.addCommand(config.command, {
    help = 'Place a saved world prop',
    restricted = config.adminAce,
}, function(source)
    if source == 0 then return end

    logProps(source, ('%s used /%s'):format(getActorLabel(source), config.command))
    TriggerClientEvent('sleepless_props:client:startedPlacement', source)
end)

lib.callback.register('sleepless_props:server:checkedAdmin', function(source)
    return isAdmin(source)
end)

exports('register', function(options)
    local resource = GetInvokingResource()
    if type(resource) ~= 'string' or resource == '' then return nil end
    return propSystem:registerRuntimeProp(resource, options)
end)

exports('update', function(id, partialOptions)
    local resource = GetInvokingResource()
    if type(resource) ~= 'string' or resource == '' then return false end
    return propSystem:updateRuntimeProp(resource, id, partialOptions)
end)

exports('delete', function(id)
    local resource = GetInvokingResource()
    if type(resource) ~= 'string' or resource == '' then return false end
    return propSystem:deleteRuntimeProp(resource, id)
end)

exports('clear', function()
    local resource = GetInvokingResource()
    if type(resource) ~= 'string' or resource == '' then return end
    propSystem:clearRuntimeProps(resource)
end)

exports('getProp', function(id)
    local resource = GetInvokingResource()
    if type(resource) ~= 'string' or resource == '' then return nil end
    return propSystem:getRuntimeProp(resource, id)
end)

exports('setMetadata', function(id, metadata)
    local resource = GetInvokingResource()
    if type(resource) ~= 'string' or resource == '' then return false end
    return propSystem:setRuntimePropMetadata(resource, id, metadata)
end)
