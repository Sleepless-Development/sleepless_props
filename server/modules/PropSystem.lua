local db = require 'server.modules.db'
local grid = exports.sleepless_grid

local function gridStarted()
    return GetResourceState('sleepless_grid') == 'started'
end

local ROOT_SKIP = {
    object = true,
    spawnToken = true,
}

local IGNORED_UPDATE = {
    id = true,
    resource = true,
    object = true,
    cellId = true,
    spawnToken = true,
}

local function copyValue(value, depth)
    local kind = type(value)
    if kind == 'function' or kind == 'userdata' then
        return nil, true
    end

    if kind ~= 'table' or depth <= 0 then
        return value, false
    end

    local copy = {}
    for key, entry in pairs(value) do
        if type(key) ~= 'function' then
            local copied, skip = copyValue(entry, depth - 1)
            if not skip then
                copy[key] = copied
            end
        end
    end

    return copy, false
end

local function clientCopy(propData)
    local copy = copyValue(propData, 4)
    for key in pairs(ROOT_SKIP) do
        copy[key] = nil
    end
    return copy
end

local function isFrozenValue(value)
    return value ~= 0 and value ~= false
end

---@class PropSystemServer
local PropSystemServer = lib.class('PropSystemServer')

function PropSystemServer:constructor()
    self.props = {}
    self.runtimeProps = {}
    self.loaded = false

    AddEventHandler('onResourceStop', function(resource)
        self:clearRuntimeProps(resource)
    end)

    self:loadProps()
end

function PropSystemServer:loadProps()
    db.tryCreateDBTable()

    local dbProps = db.fetchProps()

    for i = 1, #dbProps do
        local row = dbProps[i]
        local coords = vec3(row.pos_x, row.pos_y, row.pos_z)
        local cellId = grid:getCellIdFromCoords(coords)
        local id = tonumber(row.id) or row.id

        self.props[cellId] = self.props[cellId] or {}
        self.props[cellId][id] = {
            model = row.model,
            cellId = cellId,
            id = id,
            pos = coords,
            rot = vec3(row.rot_x, row.rot_y, row.rot_z),
            isFrozen = isFrozenValue(row.is_frozen),
            type = row.type,
        }
    end

    self.loaded = true
end

function PropSystemServer:payloadForCell(cellId)
    local cellProps = self.props[cellId]
    if not cellProps then return nil end

    local payload = {}
    local count = 0

    for id, propData in pairs(cellProps) do
        payload[id] = clientCopy(propData)
        count = count + 1
    end

    if count == 0 then return nil end
    return payload
end

function PropSystemServer:syncCellToPlayer(playerId, cellId)
    if not gridStarted() then return end

    local payload = self:payloadForCell(cellId)
    if not payload then return end
    TriggerClientEvent('sleepless_props:client:syncedCell', playerId, cellId, payload)
end

function PropSystemServer:broadcastPlace(propData)
    if not gridStarted() then return end
    grid:triggerClientEventForCellAndBuffer(propData.pos, 0, 'sleepless_props:client:placedProp', clientCopy(propData))
end

function PropSystemServer:broadcastDelete(pos, cellId, id)
    if not gridStarted() then return end
    grid:triggerClientEventForCellAndBuffer(pos, 0, 'sleepless_props:client:deletedProp', cellId, id)
end

function PropSystemServer:broadcastUpdate(oldProp, newProp)
    if not gridStarted() then return end
    grid:triggerClientEventForCellAndBuffer(newProp.pos, 0, 'sleepless_props:client:updatedProp', clientCopy(oldProp), clientCopy(newProp))
end

function PropSystemServer:findProp(id)
    for cellId, cellProps in pairs(self.props) do
        if cellProps[id] then
            return cellProps[id], cellId
        end
    end

    local numericId = tonumber(id)
    if not numericId or numericId == id then return nil end

    for cellId, cellProps in pairs(self.props) do
        if cellProps[numericId] then
            return cellProps[numericId], cellId
        end
    end
end

function PropSystemServer:deleteSavedProp(id)
    local existing, cellId = self:findProp(id)
    if not existing or not tonumber(existing.id) then return false end

    db.deleteProp(existing.id)

    local cellProps = self.props[cellId]
    if cellProps then
        cellProps[existing.id] = nil
    end

    self:broadcastDelete(existing.pos, cellId, existing.id)
    return true
end

function PropSystemServer:moveSavedProp(id, pos, rot)
    if type(pos) ~= 'vector3' or type(rot) ~= 'vector3' then return false end

    local existing, oldCellId = self:findProp(id)
    if not existing or not tonumber(existing.id) then return false end

    local oldPos = existing.pos
    local oldCopy = clientCopy(existing)
    local newCellId = grid:getCellIdFromCoords(pos)

    existing.pos = pos
    existing.rot = rot
    existing.cellId = newCellId

    if oldCellId ~= newCellId then
        self.props[oldCellId][existing.id] = nil
        self.props[newCellId] = self.props[newCellId] or {}
        self.props[newCellId][existing.id] = existing
        self:broadcastDelete(oldPos, oldCellId, existing.id)
        self:broadcastPlace(existing)
    else
        self:broadcastUpdate(oldCopy, existing)
    end

    db.updateProp(existing.id, pos, rot)
    return true
end

function PropSystemServer:addNewProp(creatorId, propData)
    local pos = propData.pos
    local rot = type(propData.rot) == 'vector3' and propData.rot or vec3(0.0, 0.0, 0.0)
    local propType = type(propData.type) == 'string' and propData.type or 'static'
    local isFrozen = propData.isFrozen ~= false
    local cellId = grid:getCellIdFromCoords(pos)
    local id = db.saveProp(creatorId, propData.model, propType, pos, rot, isFrozen)

    if not id then return nil end

    local stored = {
        model = propData.model,
        cellId = cellId,
        id = id,
        pos = pos,
        rot = rot,
        isFrozen = isFrozen,
        type = propType,
    }

    self.props[cellId] = self.props[cellId] or {}
    self.props[cellId][id] = stored
    self:broadcastPlace(stored)
    return stored
end

---@param resource string
---@param options runtimePropData
---@return string?
function PropSystemServer:registerRuntimeProp(resource, options)
    if type(options) ~= 'table' then return nil end
    if type(options.model) ~= 'string' and type(options.model) ~= 'number' then return nil end
    if type(options.pos) ~= 'vector3' then return nil end

    local propData = {
        model = options.model,
        pos = options.pos,
        rot = type(options.rot) == 'vector3' and options.rot or vec3(0.0, 0.0, 0.0),
        type = type(options.type) == 'string' and options.type or 'static',
        isFrozen = options.isFrozen ~= false,
        metadata = type(options.metadata) == 'table' and options.metadata or nil,
        options = type(options.options) == 'table' and options.options or nil,
        interactType = type(options.interactType) == 'string' and options.interactType or nil,
        onSpawn = type(options.onSpawn) == 'function' and options.onSpawn or nil,
        onDespawn = type(options.onDespawn) == 'function' and options.onDespawn or nil,
        resource = resource,
        id = options.id == nil and ('%s_%s'):format(resource, lib.string.random('......')) or tostring(options.id),
    }

    propData.cellId = grid:getCellIdFromCoords(propData.pos)
    self.runtimeProps[resource] = self.runtimeProps[resource] or {}

    local oldProp = self.runtimeProps[resource][propData.id]
    if oldProp then
        if self.props[oldProp.cellId] then
            self.props[oldProp.cellId][propData.id] = nil
        end
        self:broadcastDelete(oldProp.pos, oldProp.cellId, propData.id)
    end

    self.props[propData.cellId] = self.props[propData.cellId] or {}
    self.props[propData.cellId][propData.id] = propData
    self.runtimeProps[resource][propData.id] = propData
    self:broadcastPlace(propData)
    return propData.id
end

---@param resource string
---@param id string|number
---@param partialOptions table
---@return boolean
function PropSystemServer:updateRuntimeProp(resource, id, partialOptions)
    if type(id) ~= 'string' and type(id) ~= 'number' then return false end
    if type(partialOptions) ~= 'table' then return false end

    local resourceProps = self.runtimeProps[resource]
    if not resourceProps then return false end

    id = tostring(id)
    local propData = resourceProps[id]
    if not propData then return false end

    local oldCellId = propData.cellId
    local oldPos = propData.pos
    local oldRot = propData.rot
    local oldCopy = clientCopy(propData)

    for key, value in pairs(partialOptions) do
        if not IGNORED_UPDATE[key] then
            propData[key] = value
        end
    end

    if type(propData.pos) ~= 'vector3' then
        propData.pos = oldPos
    end

    if type(propData.rot) ~= 'vector3' then
        propData.rot = oldRot
    end

    propData.id = id
    propData.resource = resource
    propData.cellId = grid:getCellIdFromCoords(propData.pos)

    if oldCellId ~= propData.cellId then
        if self.props[oldCellId] then
            self.props[oldCellId][id] = nil
        end

        self:broadcastDelete(oldPos, oldCellId, id)
        self.props[propData.cellId] = self.props[propData.cellId] or {}
        self.props[propData.cellId][id] = propData
        self:broadcastPlace(propData)
    else
        self:broadcastUpdate(oldCopy, propData)
    end

    return true
end

---@param resource string
---@param id string|number
---@return boolean
function PropSystemServer:deleteRuntimeProp(resource, id)
    local resourceProps = self.runtimeProps[resource]
    if not resourceProps or (type(id) ~= 'string' and type(id) ~= 'number') then return false end

    id = tostring(id)
    local propData = resourceProps[id]
    if not propData then return false end

    if self.props[propData.cellId] then
        self.props[propData.cellId][id] = nil
    end

    self:broadcastDelete(propData.pos, propData.cellId, id)
    resourceProps[id] = nil

    if not next(resourceProps) then
        self.runtimeProps[resource] = nil
    end

    return true
end

---@param resource string
---@param id string|number
---@return table?
function PropSystemServer:getRuntimeProp(resource, id)
    local resourceProps = self.runtimeProps[resource]
    if not resourceProps or (type(id) ~= 'string' and type(id) ~= 'number') then return nil end

    local propData = resourceProps[tostring(id)]
    if not propData then return nil end

    local copy = {}
    for key, value in pairs(propData) do
        if key ~= 'object' and key ~= 'spawnToken' then
            if key == 'metadata' and type(value) == 'table' then
                copy.metadata = copyValue(value, 4)
            else
                copy[key] = value
            end
        end
    end

    return copy
end

---@param resource string
---@param id string|number
---@param metadata table
---@return boolean
function PropSystemServer:setRuntimePropMetadata(resource, id, metadata)
    if type(metadata) ~= 'table' then return false end
    return self:updateRuntimeProp(resource, id, { metadata = metadata })
end

---@param resource string
function PropSystemServer:clearRuntimeProps(resource)
    local resourceProps = self.runtimeProps[resource]
    if not resourceProps then return end

    for id, propData in pairs(resourceProps) do
        if self.props[propData.cellId] then
            self.props[propData.cellId][id] = nil
        end
        self:broadcastDelete(propData.pos, propData.cellId, id)
    end

    self.runtimeProps[resource] = nil
end

return PropSystemServer:new()
