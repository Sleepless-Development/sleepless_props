local ESX = exports.es_extended:getSharedObject()

local function getCreatorId(source)
    local player = ESX.GetPlayerFromId(source)
    if not player then return end

    local identifier = player.getIdentifier()
    if type(identifier) ~= 'string' or identifier == '' then return end
    return identifier
end

return {
    getCreatorId = getCreatorId,
}
