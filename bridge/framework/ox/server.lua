local Ox = require '@ox_core.lib.init'

local function getCreatorId(source)
    local player = Ox.GetPlayer(source)
    if not player or player.charId == nil or player.charId == '' then return end
    return player.charId
end

return {
    getCreatorId = getCreatorId,
}
