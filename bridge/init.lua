local function isResourceStarted(resource)
    local state = GetResourceState(resource)
    return state == 'started' or state == 'starting'
end

local function loadFramework()
    if isResourceStarted('qbx_core') then
        return require 'bridge.framework.qbx.server'
    elseif isResourceStarted('qb-core') then
        return require 'bridge.framework.qb.server'
    elseif isResourceStarted('ox_core') then
        return require 'bridge.framework.ox.server'
    elseif isResourceStarted('es_extended') then
        return require 'bridge.framework.esx.server'
    end
end

local framework = loadFramework()

local function getCreatorId(source)
    if framework then
        local id = framework.getCreatorId(source)
        if id ~= nil and id ~= '' then
            return tostring(id)
        end
    end

    return GetPlayerIdentifierByType(source, 'license2')
        or GetPlayerIdentifierByType(source, 'license')
        or ('player:%s'):format(source)
end

return {
    getCreatorId = getCreatorId,
}
