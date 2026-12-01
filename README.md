# sleepless_props

Persistent world props for FiveM. Saved props and server runtime props stream with sleepless_grid in routing bucket 0.

![](https://img.shields.io/github/downloads/Sleepless-Development/sleepless_props/total?logo=github)
![](https://img.shields.io/github/downloads/Sleepless-Development/sleepless_props/latest/total?logo=github)
![](https://img.shields.io/github/contributors/Sleepless-Development/sleepless_props?logo=github)
![](https://img.shields.io/github/v/release/Sleepless-Development/sleepless_props?logo=github)\
[![](https://badges.5metrics.dev/sleepless_props/serverRank.svg?style=for-the-badge)](https://5metrics.dev/resource/sleepless_props)
[![](https://badges.5metrics.dev/sleepless_props/servers.svg?style=for-the-badge)](https://5metrics.dev/resource/sleepless_props)
[![](https://badges.5metrics.dev/sleepless_props/players.svg?style=for-the-badge)](https://5metrics.dev/resource/sleepless_props)

## Features

- Saved props stored in `placed_props`, created on start
- Clients spawn props only for grid cells they are streaming
- Saved props and server runtime props stay in routing bucket 0
- Admin editor on `/newprop` for placing, moving, and deleting saved props
- Server runtime props owned by the invoking resource, removed when it stops
- Client runtime props with spawn callbacks and interact options on that client, in the routing bucket that client is streaming
- Creator id from Qbox, QBCore, ox_core, or ESX, then `license2`, then `license`, then a `player:` id for that server id

## Dependencies

- [ox_lib](https://github.com/communityox/ox_lib)
- [oxmysql](https://github.com/communityox/oxmysql)
- [sleepless_grid](https://github.com/Sleepless-Development/sleepless_grid)

[object_gizmo](https://github.com/DemiAutomatic/object_gizmo) is required for the editor. Move and delete use [ox_target](https://github.com/communityox/ox_target). [sleepless_interact](https://github.com/Sleepless-Development/sleepless_interact) provides that target.

## Installation

1. Download the resource.
2. Place the `sleepless_props` folder in your resources directory. Keep the folder name.
3. Add it to `server.cfg` after the resources it calls:

```cfg
ensure ox_lib
ensure oxmysql
ensure sleepless_grid
ensure object_gizmo
ensure sleepless_interact
ensure sleepless_props
```

## Documentation

https://sleeplessdevelopment.dev/docs/props

## Download

[Sleepless-Development/sleepless_props](https://github.com/Sleepless-Development/sleepless_props)

## Usage

Place a synced prop from the server. The invoking resource owns it.

```lua
local id = exports.sleepless_props:register({
    model = 'prop_box_wood02a_pu',
    pos = vec3(0.0, 0.0, 72.0),
    rot = vec3(0.0, 0.0, 0.0),
})
```

`/newprop` opens the editor for players allowed by `config.adminAce` (default `group.admin`).

Register a client-only prop from the client:

```lua
exports.sleepless_props:registerRuntimeProps({
    model = 'prop_box_wood02a_pu',
    pos = vec3(0.0, 0.0, 72.0),
    rot = vec3(0.0, 0.0, 0.0),
})
```

## Configuration

`config.lua` is shared. `debug` defaults to `false` and only prints a server line when an admin places a prop. The editor command stays available and follows `adminAce`.

## License

[GPL-3.0](LICENSE)
