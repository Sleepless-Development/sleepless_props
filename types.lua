---@meta

---@class PropData
---@field type string
---@field model string
---@field pos vector3
---@field rot vector3
---@field id? number|string
---@field isFrozen? boolean
---@field metadata? table
---@field cellId? string
---@field object? number
---@field bucket? number | string

---@class runtimePropData : PropData
---@field id string
---@field resource? string
---@field onSpawn? fun(propData: runtimePropData): nil
---@field onDespawn? fun(propData: runtimePropData): nil
---@field options? OxTargetOption[] | InteractOption[]
---@field interactType? "ox_target" | "interact"

---@class PropTypeData
---@field label string
---@field type string
---@field filter? table<number, boolean>
---@field onSpawn? fun(propData: PropData): nil
---@field onDespawn? fun(propData: PropData): nil

---@class PropSystemClient : OxClass
---@field editMode boolean
---@field props table<string, table<number|string, PropData>>
---@field runtimeProps table<string, table<string, PropData>>
---@field propTypes table<string, PropTypeData>
---@field registerPropType fun(self: PropSystemClient, propTypeData: PropTypeData): nil
---@field registerRuntimeProps fun(self: PropSystemClient, resource: string, props: runtimePropData): nil
---@field unregisterRuntimeProps fun(self: PropSystemClient, resource: string): nil
---@field spawnProp fun(self: PropSystemClient, propData: PropData|runtimePropData): nil
---@field despawnProp fun(self: PropSystemClient, propData: PropData|runtimePropData): nil
---@field spawnPropsForCell fun(self: PropSystemClient, cellId: string): nil
---@field despawnPropsForCell fun(self: PropSystemClient, cellId: string): nil

---@class PropSystemServer : OxClass
---@field props table<string, table<number|string, PropData>>
---@field runtimeProps table<string, table<string, runtimePropData>>
---@field loaded boolean
---@field loadProps fun(self: PropSystemServer): nil
---@field deleteProp fun(self: PropSystemServer, propData: PropData): nil
---@field addNewProp fun(self: PropSystemServer, source: number, propData: PropData): nil
---@field registerRuntimeProp fun(self: PropSystemServer, resource: string, options: runtimePropData): string
---@field updateRuntimeProp fun(self: PropSystemServer, resource: string, id: string, partialOptions: table): boolean
---@field deleteRuntimeProp fun(self: PropSystemServer, resource: string, id: string): boolean
---@field getRuntimeProp fun(self: PropSystemServer, resource: string, id: string): runtimePropData?
---@field setRuntimePropMetadata fun(self: PropSystemServer, resource: string, id: string, metadata: table): boolean
---@field clearRuntimeProps fun(self: PropSystemServer, resource: string): nil

exports.sleepless_props = {}

---`client` Register a prop type with custom spawn/despawn handlers
---@param propTypeData PropTypeData
function exports.sleepless_props:registerPropType(propTypeData) end

---`client` Register runtime props that will be spawned client-side and cleaned up when the invoking resource stops
---@param props PropData[]|PropData
---@return string[]
function exports.sleepless_props:registerRuntimeProps(props) end

---`server` Register a single synced runtime prop. Returns assigned id. Upserts if id already exists.
---@param options runtimePropData
---@return string?
function exports.sleepless_props:register(options) end

---`server` Partially update an existing runtime prop by id. Handles cell migration if pos changes.
---@param id string
---@param partialOptions table
---@return boolean
function exports.sleepless_props:update(id, partialOptions) end

---`server` Delete a single runtime prop by id.
---@param id string
---@return boolean
function exports.sleepless_props:delete(id) end

---`server` Clear all runtime props for the invoking resource.
function exports.sleepless_props:clear() end

---`server` Get runtime prop data by id.
---@param id string
---@return runtimePropData?
function exports.sleepless_props:getProp(id) end

---`server` Set metadata on a runtime prop by id.
---@param id string
---@param metadata table
---@return boolean
function exports.sleepless_props:setMetadata(id, metadata) end
