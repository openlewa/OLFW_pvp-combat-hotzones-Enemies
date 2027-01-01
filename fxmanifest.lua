fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pvp-combat-hotzones-Enemies'
author 'openlewa'
description 'Merryweather mercenaries and copied helper-unit attackers for hotzones'
version '1.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua'
}

client_script 'client.lua'
server_script 'server.lua'

dependency 'pvp-zones'
