local QBX = exports.qbx_core

local function getCreatorId(source)
    local player = QBX:GetPlayer(source)
    local citizenid = player and player.PlayerData and player.PlayerData.citizenid
    if type(citizenid) ~= 'string' or citizenid == '' then return end
    return citizenid
end

return {
    getCreatorId = getCreatorId,
}
