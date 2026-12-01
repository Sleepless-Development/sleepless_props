local placer = {
    inPlacer = false,
    object = nil,
}

local getPropTypes

function placer.setPropTypesProvider(fn)
    getPropTypes = fn
end

local function resourceStarted(resource)
    local state = GetResourceState(resource)
    return state == 'started' or state == 'starting'
end

local function clearPreview()
    local object = placer.object
    placer.object = nil

    if object and DoesEntityExist(object) then
        DeleteEntity(object)
    end
end

function placer.moveObject(object)
    if not resourceStarted('object_gizmo') then
        placer.inPlacer = false
        return nil
    end

    placer.inPlacer = true

    local placementData = exports.object_gizmo:useGizmo(object, {
        showControls = true,
        outline = false,
        enableCursorToggle = true,
    })

    placer.inPlacer = false
    return placementData
end

local function drawBoundingBox(object)
    local min, max = GetModelDimensions(GetEntityModel(object))
    local objPos = GetEntityCoords(object)
    local rot = GetEntityRotation(object, 2)

    local rotRad = {
        x = math.rad(rot.x),
        y = math.rad(rot.y),
        z = math.rad(rot.z),
    }

    local cosX, sinX = math.cos(rotRad.x), math.sin(rotRad.x)
    local cosY, sinY = math.cos(rotRad.y), math.sin(rotRad.y)
    local cosZ, sinZ = math.cos(rotRad.z), math.sin(rotRad.z)

    local rotMatrix = {
        {
            cosZ * cosY,
            cosZ * sinY * sinX - sinZ * cosX,
            cosZ * sinY * cosX + sinZ * sinX,
        },
        {
            sinZ * cosY,
            sinZ * sinY * sinX + cosZ * cosX,
            sinZ * sinY * cosX - cosZ * sinX,
        },
        {
            -sinY,
            cosY * sinX,
            cosY * cosX,
        },
    }

    local function transformToWorld(localVec)
        local x = localVec.x * rotMatrix[1][1] + localVec.y * rotMatrix[1][2] + localVec.z * rotMatrix[1][3]
        local y = localVec.x * rotMatrix[2][1] + localVec.y * rotMatrix[2][2] + localVec.z * rotMatrix[2][3]
        local z = localVec.x * rotMatrix[3][1] + localVec.y * rotMatrix[3][2] + localVec.z * rotMatrix[3][3]
        return objPos + vector3(x, y, z)
    end

    local cornersLocal = {
        vector3(min.x, min.y, min.z),
        vector3(max.x, min.y, min.z),
        vector3(max.x, max.y, min.z),
        vector3(min.x, max.y, min.z),
        vector3(min.x, min.y, max.z),
        vector3(max.x, min.y, max.z),
        vector3(max.x, max.y, max.z),
        vector3(min.x, max.y, max.z),
    }

    local corners = {}
    for i = 1, #cornersLocal do
        corners[i] = transformToWorld(cornersLocal[i])
    end

    local edges = {
        { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 1 },
        { 5, 6 }, { 6, 7 }, { 7, 8 }, { 8, 5 },
        { 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 },
    }

    for i = 1, #edges do
        local edge = edges[i]
        local startPos = corners[edge[1]]
        local endPos = corners[edge[2]]
        DrawLine(startPos.x, startPos.y, startPos.z, endPos.x, endPos.y, endPos.z, 255, 0, 0, 255)
    end
end

local function createPreviewObject(model, coords)
    if not IsModelValid(model) then return nil end

    local ok = pcall(lib.requestModel, model, 5000)
    if not ok or not HasModelLoaded(model) then
        return nil
    end

    local object = CreateObject(model, coords.x, coords.y, coords.z, false, false, false)
    SetModelAsNoLongerNeeded(model)

    if not DoesEntityExist(object) then
        return nil
    end

    SetEntityAlpha(object, 200, false)
    DisableCamCollisionForEntity(object)
    SetEntityCollision(object, false, false)
    SetEntityDrawOutlineColor(10, 170, 210, 200)
    SetEntityDrawOutlineShader(0)
    SetEntityDrawOutline(object, true)

    return object
end

local function startPlacement(modelName)
    if placer.inPlacer then return nil end
    placer.inPlacer = true

    local model = tonumber(modelName) or joaat(modelName)
    local object = createPreviewObject(model, GetOffsetFromEntityInWorldCoords(cache.ped, 0, 0.3, 0))

    if not object then
        lib.print.error('Failed to create object')
        placer.inPlacer = false
        return nil, 'failed'
    end

    placer.object = object

    CreateThread(function()
        while placer.inPlacer and DoesEntityExist(object) do
            DisableAllControlActions(1)
            drawBoundingBox(object)
            Wait(0)
        end
    end)

    local placementData = placer.moveObject(object)
    clearPreview()

    if not placementData then
        return nil, 'failed'
    end

    if placementData.cancelled or not placementData.position or not placementData.rotation then
        return nil, 'cancelled'
    end

    local finalCoords = placementData.position
    return {
        position = vector3(finalCoords.x, finalCoords.y, finalCoords.z),
        rotation = placementData.rotation,
        cancelled = false,
    }
end

local function getPropTypeOptions()
    local options = {}
    local propTypes = getPropTypes and getPropTypes() or {}
    local count = 0

    for propType, data in pairs(propTypes) do
        count = count + 1
        options[count] = { value = propType, label = data.label }
    end

    return options
end

RegisterNetEvent('sleepless_props:client:startedPlacement', function()
    if GetInvokingResource() then return end

    if not resourceStarted('object_gizmo') then
        lib.notify({
            title = 'Props',
            description = 'object_gizmo is not started.',
            type = 'error',
        })
        return
    end

    local input = lib.inputDialog('Prop Options', {
        { type = 'input', label = 'Model', required = true },
        { type = 'select', label = 'Type', required = true, options = getPropTypeOptions(), default = 'static' },
        { type = 'checkbox', label = 'Frozen?', checked = true },
    })

    if not input then return end

    local model = input[1]
    local propType = input[2]
    local isFrozen = input[3]
    local propTypes = getPropTypes and getPropTypes() or {}
    local selectedType = propTypes[propType]

    if selectedType and selectedType.filter and not (selectedType.filter[joaat(model)] or selectedType.filter[model]) then
        lib.notify({
            title = 'Props',
            description = 'Invalid model for this prop type.',
            type = 'error',
        })
        return
    end

    local result, reason = startPlacement(model)

    if reason == 'failed' then
        lib.notify({
            title = 'Props',
            description = 'Could not place that prop.',
            type = 'error',
        })
        return
    end

    if not result then return end

    TriggerServerEvent('sleepless_props:server:placedProp', {
        model = model,
        pos = result.position,
        rot = result.rotation,
        type = propType,
        isFrozen = isFrozen,
    })
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    placer.inPlacer = false
    clearPreview()
end)

return placer
