local defaults_path = 'mod-configs/multiplayer/MultiplayerAPI/config.lua'
local defaults = dofile(defaults_path)
local native, repeat_keys, lobby, queued, write_fails
local saves, reconnects, exits, returns = 0, 0, 0, 0
local disk, toggle
local mod = { id = 'CommunityServer' }
MPAPI = {
    id = 'MultiplayerAPI', can_load = true,
    config = {
        server_host = 'old.example', server_port = 7350, server_secure = false,
        mobile_display_name = 'Alice', chat_enabled = true,
    },
    get_current_lobby = function() return lobby end,
    matchmaking = { is_committed = function() return queued end },
    get_last_opts = function() return {} end,
    reconnect = function() reconnects = reconnects + 1 end,
    _internal = { conn = { resolve_server = function()
        return { host = defaults.server_host, port = defaults.server_port, secure = defaults.server_secure }
    end } },
}
SMODS = {
    current_mod = mod, Mods = { MultiplayerAPI = MPAPI },
    NFS = { read = function(path)
        assert(path == 'config/MultiplayerAPI.jkr')
        return disk
    end },
    load_file = function(name, id)
        if id == 'MultiplayerAPI' then return loadfile(defaults_path) end
        assert(id == 'PlayerName')
        return loadfile('static-mods/common/PlayerName/' .. name)
    end,
    save_mod_config = function(api)
        saves = saves + 1
        if not write_fails then
            local entries = {}
            for key, value in pairs(api.config) do
                local literal = type(value) == 'string' and string.format('%q', value) or tostring(value)
                entries[#entries + 1] = key .. '=' .. literal
            end
            disk = 'return {' .. table.concat(entries, ',') .. '}'
        end
        -- Pinned Steamodded can return true even if its write failed.
        return true
    end,
}
G = {
    STAGE = 1, STAGES = { MAIN_MENU = 1 },
    UIT = { R = 1, C = 2, T = 3, O = 4, ROOT = 5 },
    C = { UI = { TEXT_LIGHT = {} }, WHITE = {}, BLACK = {}, L_BLACK = {}, CLEAR = {} },
    ROOM = { T = { w = 16, h = 9 } }, CONTROLLER = {},
}
G.FUNCS = {
    overlay_menu = function(args) G.OVERLAY_MENU = args end,
    exit_overlay_menu = function() G.OVERLAY_MENU = nil end,
    exit_mods = function() exits = exits + 1 end,
    openModUI_CommunityServer = function() G.OVERLAY_MENU = {}; returns = returns + 1 end,
}
function UIBox_button(args) return args end
function DynaText(args) return args end
function create_toggle(args) toggle = args.ref_table; return args end
love = {
    graphics = { getDimensions = function() return 1200, 600 end },
    keyboard = {
        hasTextInput = function() return native end,
        hasKeyRepeat = function() return repeat_keys end,
        setTextInput = function(value) native = value end,
        setKeyRepeat = function(value) repeat_keys = value end,
    },
    update = function() end,
    textinput = function() error('Native text leaked to the game') end,
}

dofile('static-mods/multiplayer/CommunityServer/main.lua')
local funcs = G.FUNCS
local config = MPAPI.config
local function edit(action, value)
    funcs[action]()
    assert(native and repeat_keys)
    love.keypressed('end')
    for _ = 1, 64 do love.keypressed('backspace') end
    love.textinput(value)
    love.keypressed('return')
    assert(not native and not repeat_keys)
end

lobby = {}
funcs.community_server_open()
assert(not G.OVERLAY_MENU)
lobby = nil
assert(mod.config_tab())
funcs.community_server_open()
assert(toggle.server_secure == false)

edit('community_server_host', 'https://wrong.example')
funcs.community_server_save()
assert(saves == 0 and config.server_host == 'old.example')
edit('community_server_host', 'new.example')
edit('community_server_port', '65536')
funcs.community_server_save()
assert(saves == 0 and config.server_port == 7350)
edit('community_server_port', '443')
toggle.server_secure = true
funcs.community_server_save()
assert(saves == 1 and reconnects == 0)
assert(config.use_custom_server and config.server_host == 'new.example')
assert(config.server_port == 443 and config.server_secure == true)
assert(config.mobile_display_name == 'Alice' and config.chat_enabled == true)

funcs.community_server_reset()
assert(config.server_host == 'new.example')
queued = true
funcs.community_server_reconnect()
assert(saves == 1 and reconnects == 0)
queued = nil
write_fails = true
funcs.community_server_reconnect()
assert(saves == 2 and reconnects == 0 and config.server_host == 'new.example')
write_fails = nil
funcs.community_server_reconnect()
assert(saves == 3 and reconnects == 1 and config.server_host == defaults.server_host)
assert(config.server_port == defaults.server_port and config.server_secure == defaults.server_secure)

funcs.community_server_host()
G.OVERLAY_MENU = {}
love.update(0)
assert(not native and not repeat_keys)
funcs.community_server_open()
funcs.community_server_close()
assert(exits == 0 and returns == 1)
print('Community Server native input, validation, persistence and reconnect checks passed')
