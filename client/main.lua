---@class PropSystemClient
local propSystem = require 'client.modules.PropSystem'

local function fromServer()
    return GetInvokingResource() == nil
end

RegisterNetEvent('sleepless_props:client:syncedCell', function(cellId, bucket, cellProps)
    if not fromServer() then return end
    if type(cellProps) ~= 'table' then
        cellProps = {}
    end
    propSystem:applyCell(cellId, cellProps, true, bucket)
end)

RegisterNetEvent('sleepless_props:client:placedProp', function(propData)
    if not fromServer() then return end
    if type(propData) ~= 'table' or type(propData.cellId) ~= 'string' or propData.id == nil then return end
    propSystem:applyCell(propData.cellId, { [propData.id] = propData })
end)

RegisterNetEvent('sleepless_props:client:deletedProp', function(cellId, id)
    if not fromServer() then return end
    propSystem:deleteProp(cellId, id)
end)

RegisterNetEvent('sleepless_props:client:updatedProp', function(old, new)
    if not fromServer() then return end
    propSystem:updateProp(old, new)
end)

local function registerPropType(propTypeData)
    propSystem:registerPropType(propTypeData)
end
exports('registerPropType', registerPropType)

local function registerRuntimeProps(props)
    local resource = GetInvokingResource()
    if type(resource) ~= 'string' or resource == '' then return {} end
    return propSystem:registerRuntimeProps(resource, props)
end
exports('registerRuntimeProps', registerRuntimeProps)
