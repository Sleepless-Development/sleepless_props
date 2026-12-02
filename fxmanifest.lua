fx_version 'cerulean'
use_experimental_fxv2_oal 'yes'
lua54 'yes'
game 'gta5'

name 'sleepless_props'
author 'DemiAutomatic'
description 'Persistent props streamed with sleepless_grid per routing bucket'
version '1.1.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/version.lua',
    'server/main.lua',
}

files {
    'config.lua',
    'client/modules/*.lua',
}

dependencies {
    'ox_lib',
    'oxmysql',
    'sleepless_grid',
}
