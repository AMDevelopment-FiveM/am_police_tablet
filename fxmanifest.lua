fx_version 'cerulean'
game 'gta5'
author 'AM'
description 'Dansk iPad MDT og dispatch'
version '1.4.0'
ui_page 'web/index.html'
shared_script 'config.lua'
shared_script 'config/offenses.lua'
server_scripts { '@oxmysql/lib/MySQL.lua', 'server/bridge.lua', 'server/school.lua', 'server/appearance.lua', 'server/career.lua', 'server/training.lua', 'server/certificates.lua', 'server/education.lua', 'server/main.lua' }
client_scripts { 'client/appearance.lua', 'client/main.lua' }
files { 'config/offenses.lua', 'web/index.html', 'web/*.css', 'web/*.js', 'web/assets/*', 'web/assets/webfonts/*', 'web/assets/licenses/*' }
dependency 'oxmysql'

