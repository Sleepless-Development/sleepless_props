local QBCore = exports['qb-core']:GetCoreObject()

local function getCreatorId(source)
    local player = QBCore.Functions.GetPlayer(source)
    local citizenid = player and player.PlayerData and player.PlayerData.citizenid
    if type(citizenid) ~= 'string' or citizenid == '' then return end
    return citizenid
end

return {
    getCreatorId = getCreatorId,
}
