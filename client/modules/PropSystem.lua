local config = require 'config'
local placer = require 'client.modules.placer'

local function resourceStarted(resource)
    local state = GetResourceState(resource)
    return state == 'started' or state == 'starting'
end

local function modelHash(model)
    if type(model) == 'string' then
        return joaat(model)
    end

    return model
end

local function currentBucket()
    return exports.sleepless_grid:getRoutingBucket()
end

local function propBucket(propData)
    local bucket = propData and propData.bucket
    if type(bucket) ~= 'number' or bucket < 0 or bucket ~= bucket or bucket == math.huge then
        return 0
    end

    return math.floor(bucket)
end

local function asVector(value)
    if type(value) == 'vector3' then return value end
    if type(value) ~= 'table' then return nil end
    if type(value.x) ~= 'number' or type(value.y) ~= 'number' or type(value.z) ~= 'number' then return nil end
    return vec3(value.x, value.y, value.z)
end

local function storageId(id)
    if type(id) == 'number' then return id end
    if type(id) ~= 'string' then return id end

    local numericId = tonumber(id)
    if numericId and tostring(numericId) == id then
        return numericId
    end

    return id
end

local function propAt(cellProps, id)
    if not cellProps then return nil, id end
    if cellProps[id] then return cellProps[id], id end

    local numericId = tonumber(id)
    if numericId and cellProps[numericId] then
        return cellProps[numericId], numericId
    end

    return nil, id
end

---@class PropSystemClient : OxClass
local PropSystemClient = lib.class('PropSystemClient')

function PropSystemClient:constructor()
    self.editMode = false
    self.props = {}
    self.runtimeProps = {}
    self.propTypes = {
        static = {
            type = 'static',
            label = 'Static',
        },
    }

    placer.setPropTypesProvider(function()
        return self.propTypes
    end)

    exports.sleepless_grid:RegisterCellHandler(function(cellId, bucket)
        self:spawnPropsForCell(cellId, bucket)
    end, function(cellId)
        self:despawnPropsForCell(cellId)
    end)

    AddEventHandler('onResourceStop', function(resource)
        if resource == GetCurrentResourceName() then
            for cellId in pairs(self.props) do
                self:despawnPropsForCell(cellId)
            end
            return
        end

        self:unregisterRuntimeProps(resource)
    end)

    CreateThread(function()
        self.editMode = lib.callback.await('sleepless_props:server:checkedAdmin') == true
        if self.editMode then
            self:refreshEditOptions()
        end

        local nearby, bucket = lib.callback.await('sleepless_props:server:requestedNearby')
        if type(nearby) ~= 'table' then return end

        for cellId, cellProps in pairs(nearby) do
            self:applyCell(cellId, cellProps, true, bucket)
        end
    end)
end

function PropSystemClient:canSpawn(propData, bucket)
    if propData.localOnly then return true end
    if type(bucket) ~= 'number' then return false end
    return propBucket(propData) == bucket
end

function PropSystemClient:registerPropType(propTypeData)
    if type(propTypeData) ~= 'table' or type(propTypeData.type) ~= 'string' then return end

    self.propTypes[propTypeData.type] = {
        label = type(propTypeData.label) == 'string' and propTypeData.label or propTypeData.type,
        type = propTypeData.type,
        filter = propTypeData.filter,
        onSpawn = propTypeData.onSpawn,
        onDespawn = propTypeData.onDespawn,
    }

    local activeCells = exports.sleepless_grid:getActiveCells()
    for cellId in pairs(activeCells) do
        self:despawnPropsForCell(cellId)
    end

    SetTimeout(500, function()
        local cells = exports.sleepless_grid:getActiveCells()
        local bucket = currentBucket()
        for cellId in pairs(cells) do
            self:spawnPropsForCell(cellId, bucket)
        end
    end)
end

function PropSystemClient:refreshEditOptions()
    for _, cellProps in pairs(self.props) do
        for _, propData in pairs(cellProps) do
            if propData.object and DoesEntityExist(propData.object) then
                self:toggleEditOptions(propData, true)
            end
        end
    end
end

function PropSystemClient:mergeProp(existing, incoming, cellId)
    local modelChanged = modelHash(existing.model) ~= modelHash(incoming.model)
    local nextBucket = propBucket(incoming)
    local bucketChanged = propBucket(existing) ~= nextBucket
    local pos = asVector(incoming.pos)
    local rot = asVector(incoming.rot)

    existing.model = incoming.model or existing.model
    existing.pos = pos or existing.pos
    existing.rot = rot or existing.rot
    existing.type = incoming.type or existing.type
    existing.isFrozen = incoming.isFrozen
    existing.bucket = nextBucket
    existing.metadata = incoming.metadata
    existing.options = incoming.options
    existing.interactType = incoming.interactType
    existing.cellId = cellId

    if modelChanged or bucketChanged then
        self:despawnProp(existing)
        return
    end

    local object = existing.object
    if not object or not DoesEntityExist(object) or not existing.pos or not existing.rot then return end

    SetEntityCoordsNoOffset(object, existing.pos.x, existing.pos.y, existing.pos.z, false, false, true)
    SetEntityRotation(object, existing.rot.x, existing.rot.y, existing.rot.z, 2, false)
    FreezeEntityPosition(object, existing.isFrozen == true)
end

function PropSystemClient:applyCell(cellId, cellProps, replace, bucket)
    if type(cellId) ~= 'string' or type(cellProps) ~= 'table' then return end

    local syncBucket = currentBucket()
    if type(bucket) == 'number' and bucket >= 0 and bucket == bucket and bucket ~= math.huge then
        syncBucket = math.floor(bucket)
    end

    self.props[cellId] = self.props[cellId] or {}

    local incomingById = {}
    for id, incoming in pairs(cellProps) do
        if type(incoming) == 'table' then
            id = storageId(incoming.id or id)
            incoming.id = id
            incoming.pos = asVector(incoming.pos)
            incoming.rot = asVector(incoming.rot)
            if replace then
                incoming.bucket = syncBucket
            else
                incoming.bucket = propBucket(incoming)
            end
            incomingById[id] = incoming
        end
    end

    if replace then
        local staleIds = {}
        local staleCount = 0

        for id, existing in pairs(self.props[cellId]) do
            if not existing.localOnly and propBucket(existing) == syncBucket and not incomingById[id] then
                staleCount = staleCount + 1
                staleIds[staleCount] = id
            end
        end

        for i = 1, staleCount do
            local id = staleIds[i]
            local existing = self.props[cellId][id]
            if existing then
                self:despawnProp(existing)
                self.props[cellId][id] = nil
            end
        end
    end

    local streamingBucket = currentBucket()
    local active = exports.sleepless_grid:getActiveCells()[cellId] == true

    for id, incoming in pairs(incomingById) do
        local existing = self.props[cellId][id]

        if not existing or not existing.localOnly then
            if existing then
                self:mergeProp(existing, incoming, cellId)
            else
                incoming.cellId = cellId
                self.props[cellId][id] = incoming
                existing = incoming
            end

            if active and existing and self:canSpawn(existing, streamingBucket) then
                self:spawnProp(existing)
            end
        end
    end
end

function PropSystemClient:callPropHook(propData, hookName)
    local propTypeData = self.propTypes[propData.type]
    local typeHook = propTypeData and propTypeData[hookName]
    local propHook = propData[hookName]

    if typeHook then
        pcall(typeHook, propData)
    end

    if propHook then
        pcall(propHook, propData)
    end
end

function PropSystemClient:bindOptions(propData)
    if not propData.options or not propData.object then return end

    local interactType = propData.interactType or 'sleepless_interact'
    if not resourceStarted(interactType) then return end

    pcall(function()
        exports[interactType]:addLocalEntity(propData.object, propData.options)
    end)
end

function PropSystemClient:unbindOptions(propData, object)
    if not propData.options or not object then return end

    local interactType = propData.interactType or 'sleepless_interact'
    if not resourceStarted(interactType) then return end

    pcall(function()
        exports[interactType]:removeLocalEntity(object)
    end)
end

function PropSystemClient:spawnProp(propData)
    if propData.spawnToken then return end
    if propData.object and DoesEntityExist(propData.object) then return end
    propData.pos = asVector(propData.pos)
    propData.rot = asVector(propData.rot)
    if not propData.pos or not propData.rot then return end

    local model = modelHash(propData.model)
    if type(model) ~= 'number' or not IsModelValid(model) then return end

    local token = {}
    propData.spawnToken = token

    local ok = pcall(lib.requestModel, model, 5000)
    if propData.spawnToken ~= token then
        if HasModelLoaded(model) then
            SetModelAsNoLongerNeeded(model)
        end
        return
    end

    if not ok or not HasModelLoaded(model) then
        propData.spawnToken = nil
        return
    end

    local object = CreateObjectNoOffset(model, propData.pos.x, propData.pos.y, propData.pos.z, false, false, false)
    SetModelAsNoLongerNeeded(model)

    if propData.spawnToken ~= token or not DoesEntityExist(object) then
        if DoesEntityExist(object) then
            DeleteEntity(object)
        end
        if propData.spawnToken == token then
            propData.spawnToken = nil
        end
        return
    end

    SetEntityRotation(object, propData.rot.x, propData.rot.y, propData.rot.z, 2, false)
    SetEntityLodDist(object, config.lodDistance)

    if propData.isFrozen then
        FreezeEntityPosition(object, true)
    end

    propData.object = object
    propData.spawnToken = nil

    self:callPropHook(propData, 'onSpawn')
    self:bindOptions(propData)

    if self.editMode then
        self:toggleEditOptions(propData, true)
    end
end

function PropSystemClient:despawnProp(propData)
    propData.spawnToken = nil

    local object = propData.object
    if not object or not DoesEntityExist(object) then
        propData.object = nil
        return
    end

    self:callPropHook(propData, 'onDespawn')
    self:unbindOptions(propData, object)
    self:toggleEditOptions(propData, false, object)
    DeleteEntity(object)
    if propData.object == object then
        propData.object = nil
    end
end

function PropSystemClient:spawnPropsForCell(cellId, bucket)
    local cellProps = self.props[cellId]
    if not cellProps then return end

    if bucket == nil then
        bucket = currentBucket()
    end

    for _, propData in pairs(cellProps) do
        if self:canSpawn(propData, bucket) then
            self:spawnProp(propData)
        end
    end
end

function PropSystemClient:despawnPropsForCell(cellId)
    local cellProps = self.props[cellId]
    if not cellProps then return end

    for _, propData in pairs(cellProps) do
        self:despawnProp(propData)
    end
end

function PropSystemClient:deleteProp(cellId, id)
    local cellProps = self.props[cellId]
    local propData, storedId = propAt(cellProps, id)
    if not propData or propData.localOnly then return end

    self:despawnProp(propData)
    cellProps[storedId] = nil
end

function PropSystemClient:updateProp(old, new)
    if type(old) ~= 'table' or type(new) ~= 'table' then return end
    if type(old.cellId) ~= 'string' or type(new.cellId) ~= 'string' then return end

    old.id = storageId(old.id)
    new.id = storageId(new.id)
    new.pos = asVector(new.pos)
    new.rot = asVector(new.rot)
    new.bucket = propBucket(new)

    local oldCell = self.props[old.cellId]
    local existing, storedId = propAt(oldCell, old.id)
    old.id = storedId

    if existing and existing.localOnly then return end

    if old.cellId ~= new.cellId then
        if existing then
            self:despawnProp(existing)
            oldCell[old.id] = nil
        end

        self.props[new.cellId] = self.props[new.cellId] or {}
        self.props[new.cellId][new.id] = new

        if exports.sleepless_grid:getActiveCells()[new.cellId] and self:canSpawn(new, currentBucket()) then
            self:spawnProp(new)
        end
        return
    end

    self.props[new.cellId] = self.props[new.cellId] or {}

    if existing then
        self:mergeProp(existing, new, new.cellId)
    else
        self.props[new.cellId][new.id] = new
        existing = new
    end

    if exports.sleepless_grid:getActiveCells()[new.cellId] and self:canSpawn(existing, currentBucket()) then
        self:spawnProp(existing)
    end
end

function PropSystemClient:moveProp(propData)
    local newPlacement = placer.moveObject(propData.object)
    if not newPlacement or newPlacement.cancelled or not newPlacement.position or not newPlacement.rotation then return end

    propData.pos = newPlacement.position
    propData.rot = newPlacement.rotation
    propData.cellId = exports.sleepless_grid:getCellIdFromCoords(newPlacement.position)

    TriggerServerEvent('sleepless_props:server:updatedProp', {
        id = propData.id,
        pos = propData.pos,
        rot = propData.rot,
    })
end

function PropSystemClient:toggleEditOptions(propData, enabled, object)
    object = object or propData.object
    if not tonumber(propData.id) or not object or not DoesEntityExist(object) then return end
    if not resourceStarted('ox_target') then return end

    if enabled then
        exports.ox_target:addLocalEntity(object, {
            {
                name = 'PropEdit:Move',
                label = 'Move',
                icon = 'up-down-left-right',
                canInteract = function()
                    return self.editMode and not placer.inPlacer
                end,
                onSelect = function()
                    self:moveProp(propData)
                end,
            },
            {
                name = 'PropEdit:Delete',
                label = 'Delete',
                icon = 'trash',
                canInteract = function()
                    return self.editMode and not placer.inPlacer
                end,
                onSelect = function()
                    TriggerServerEvent('sleepless_props:server:deletedProp', {
                        id = propData.id,
                    })
                end,
            },
        })
        return
    end

    exports.ox_target:removeLocalEntity(object, {
        'PropEdit:Move',
        'PropEdit:Delete',
    })
end

---@param resource string
---@param props PropData[]|PropData
---@return string[]
function PropSystemClient:registerRuntimeProps(resource, props)
    if type(props) ~= 'table' then return {} end

    if lib.table.type(props) == 'hash' then
        props = { props }
    end

    local propGroupId = lib.string.random('......')
    self.runtimeProps[resource] = self.runtimeProps[resource] or {}

    local activeCells = exports.sleepless_grid:getActiveCells()
    local bucket = currentBucket()
    local ids = {}
    local count = 0

    for i = 1, #props do
        local propData = props[i]
        if type(propData) == 'table' and propData.pos and propData.model then
            propData.type = propData.type or 'static'
            propData.isFrozen = propData.isFrozen ~= false
            propData.cellId = exports.sleepless_grid:getCellIdFromCoords(propData.pos)
            propData.id = tostring(propData.id or ('%s_%s_%s'):format(resource, propGroupId, i))
            propData.resource = resource
            propData.localOnly = true
            propData.rot = type(propData.rot) == 'vector3' and propData.rot or vec3(0.0, 0.0, 0.0)

            self.props[propData.cellId] = self.props[propData.cellId] or {}
            self.props[propData.cellId][propData.id] = propData
            self.runtimeProps[resource][propData.id] = propData

            count = count + 1
            ids[count] = propData.id

            if activeCells[propData.cellId] and self:canSpawn(propData, bucket) then
                self:spawnProp(propData)
            end
        end
    end

    return ids
end

---@param resource string
function PropSystemClient:unregisterRuntimeProps(resource)
    local resourceProps = self.runtimeProps[resource]
    if not resourceProps then return end

    for id, propData in pairs(resourceProps) do
        self:despawnProp(propData)

        local cellProps = self.props[propData.cellId]
        if cellProps then
            cellProps[id] = nil
        end
    end

    self.runtimeProps[resource] = nil
end

return PropSystemClient:new()
