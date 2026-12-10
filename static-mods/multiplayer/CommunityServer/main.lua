local mod = SMODS.current_mod
local input = assert(SMODS.load_file('native_input.lua', 'PlayerName'))()
local utf8 = require('utf8')
local panel
local editor

local function get_api()
    local api = SMODS.Mods.MultiplayerAPI
    if api and api == MPAPI and api.can_load and not api.disabled
        and type(api.config) == 'table' then return api end
end

local function edit_blocker(api)
    if not api then return 'Multiplayer API is unavailable.' end
    if G.STAGE ~= G.STAGES.MAIN_MENU then return 'Return to the main menu to change servers.' end
    if api.get_current_lobby() or api.matchmaking.is_committed() then
        return 'Leave your lobby or matchmaking queue before changing servers.'
    end
end

local function stop_input()
    if editor then
        input.stop(editor)
        editor = nil
    end
end

local function close_panel()
    stop_input()
    panel = nil
    local open_mod = G.FUNCS['openModUI_' .. mod.id]
    if open_mod then
        open_mod()
    else
        G.FUNCS.exit_mods()
        G.FUNCS.exit_overlay_menu()
    end
end

local function refresh_fields()
    -- Keep long pasted hostnames from expanding the panel past the screen.
    for _, key in ipairs({'server_host', 'server_port'}) do
        local field = panel[key]
        local display = field.display
        local length = utf8.len(display)
        field.preview = length and length > 42 and ('...' .. display:sub(utf8.offset(display, -39)))
            or display
    end
end

local function set_field(field, value)
    value = tostring(value)
    field.value = utf8.len(value) and value or ''
    field.cursor = #field.value
    field.composition = ''
    field.display = field.value
end

local function focus_field(field)
    if editor and editor.composition ~= '' then
        panel.message = 'Finish typing before switching fields.'
        return
    end
    if editor then editor.display = editor.value end
    stop_input()
    editor = field
    panel.message = ''
    input.refresh(editor)
    refresh_fields()
    input.start(editor)
end

G.FUNCS.community_server_host = function()
    if panel then focus_field(panel.server_host) end
end

G.FUNCS.community_server_port = function()
    if panel then focus_field(panel.server_port) end
end

local function valid_host(host)
    if #host == 0 or #host > 253 then return false end
    -- Accept DNS names (including localhost) and IPv4 literals. A trailing
    -- dot is valid on a fully qualified DNS name.
    local labels = host:gsub('%.$', '')
    if labels == '' or labels:sub(1, 1) == '.' or labels:sub(-1) == '.'
        or labels:find('..', 1, true) then return false end
    for label in labels:gmatch('[^.]+') do
        if #label > 63 or not label:match('^[a-zA-Z0-9%-]+$')
            or label:sub(1, 1) == '-' or label:sub(-1) == '-' then return false end
    end
    return true
end

local function persist(api, changes)
    local ok, saved = pcall(function()
        if api.save_mod_config then return api.save_mod_config(api) ~= false end
        if not SMODS.save_mod_config(api) then return false end
        -- This Steamodded version can report success when NFS.write returned
        -- an error. Verify the settings before reconnecting to the new host.
        local serialized = SMODS.NFS.read('config/MultiplayerAPI.jkr')
        local config = assert(load(serialized, '=MultiplayerAPI saved settings', 't', {}))()
        for key, value in pairs(changes) do
            if config[key] ~= value then return false end
        end
        return true
    end)
    return ok and saved
end

local function save(reconnect)
    if not panel then return end
    local api = get_api()
    local blocker = edit_blocker(api)
    if blocker then
        panel.message = blocker
        return
    end
    if editor and editor.composition ~= '' then
        panel.message = 'Finish typing before saving.'
        return
    end

    local host = panel.server_host.value:match('^%s*(.-)%s*$')
    local port_text = panel.server_port.value:match('^%s*(.-)%s*$')
    local port = port_text:match('^%d+$') and tonumber(port_text)
    if not valid_host(host) then
        panel.message = 'Enter a hostname or IPv4 address without a scheme or port.'
        return
    end
    if not port or port < 1 or port > 65535 then
        panel.message = 'Enter a port from 1 to 65535.'
        return
    end

    local changes = {
        use_custom_server = true,
        server_host = host,
        server_port = port,
        server_secure = panel.server_secure,
    }
    local config = api.config
    local previous = {}
    for key, value in pairs(changes) do
        previous[key] = config[key]
        config[key] = value
    end
    if not persist(api, changes) then
        for key in pairs(changes) do config[key] = previous[key] end
        panel.message = 'Could not save server settings.'
        return
    end

    stop_input()
    set_field(panel.server_host, host)
    set_field(panel.server_port, port)
    refresh_fields()
    panel.message = 'Saved. Applies on the next connection.'
    if reconnect and api.get_last_opts() then
        local started = pcall(api.reconnect)
        panel.message = started and 'Saved. Reconnecting.' or 'Saved. Restart Balatro to reconnect.'
    end
end

G.FUNCS.community_server_save = function() save(false) end
G.FUNCS.community_server_reconnect = function() save(true) end
G.FUNCS.community_server_close = function()
    if panel then close_panel() end
end

G.FUNCS.community_server_reset = function()
    if not panel then return end
    local ok, defaults = pcall(function()
        return assert(SMODS.load_file('config.lua', 'MultiplayerAPI'))()
    end)
    if not ok or type(defaults) ~= 'table' or type(defaults.server_host) ~= 'string'
        or type(defaults.server_port) ~= 'number' or type(defaults.server_secure) ~= 'boolean' then
        panel.message = 'Could not read the bundled server defaults.'
        return
    end

    stop_input()
    set_field(panel.server_host, defaults.server_host)
    set_field(panel.server_port, defaults.server_port)
    panel.server_secure = defaults.server_secure
    refresh_fields()
    panel.message = 'Bundled defaults loaded. Save to apply.'
end

local function text(label, scale)
    return { n = G.UIT.T, config = { text = label, scale = scale, colour = G.C.UI.TEXT_LIGHT } }
end

local function dynamic(ref, key, scale)
    return { n = G.UIT.O, config = { object = DynaText({
        string = {{ ref_table = ref, ref_value = key }},
        colours = {G.C.WHITE}, scale = scale, silent = true,
    }) } }
end

local function row(nodes)
    return { n = G.UIT.R, config = { align = 'cm', padding = 0.07 }, nodes = nodes }
end

local function field(label, state, action, width)
    return { n = G.UIT.C, config = { align = 'cm', padding = 0.05 }, nodes = {
        row({text(label, 0.34)}),
        { n = G.UIT.R, config = {
            align = 'cm', minw = width, minh = 0.65, colour = G.C.BLACK, r = 0.1, button = action,
        }, nodes = {dynamic(state, 'preview', 0.37)} },
    } }
end

local function button(label, action, width)
    return { n = G.UIT.C, config = { align = 'cm', padding = 0.05 }, nodes = {
        UIBox_button({ label = {label}, button = action, minw = width, minh = 0.6, scale = 0.33 }),
    } }
end

G.FUNCS.community_server_open = function()
    local api = get_api()
    if panel or edit_blocker(api) then return end
    local config = api.config
    local endpoint = api._internal.conn.resolve_server()
    panel = {
        server_host = { limit = 253, limit_message = 'Hostname is too long.' },
        server_port = { limit = 5, limit_message = 'Port must be 1 to 65535.' },
        server_secure = config.server_secure,
        message = '',
    }
    if panel.server_secure == nil then panel.server_secure = endpoint.secure end
    set_field(panel.server_host, config.server_host or endpoint.host or '')
    set_field(panel.server_port, config.server_port or endpoint.port or '')
    refresh_fields()

    G.FUNCS.overlay_menu({ config = { no_esc = true }, definition = {
        n = G.UIT.ROOT,
        config = { align = 'tm', minw = G.ROOM.T.w, minh = G.ROOM.T.h,
            padding = 0.12, colour = G.C.L_BLACK },
        nodes = {
            row({text('Community Server', 0.48)}),
            row({
                field('Hostname', panel.server_host, 'community_server_host', 8),
                field('Port', panel.server_port, 'community_server_port', 2),
            }),
            row({create_toggle({ label = 'HTTPS', ref_table = panel, ref_value = 'server_secure' })}),
            row({dynamic(panel, 'message', 0.32)}),
            row({
                button('Back', 'community_server_close', 1.7),
                button('Reset to Defaults', 'community_server_reset', 3.1),
                button('Save', 'community_server_save', 1.8),
                button('Save & Reconnect', 'community_server_reconnect', 3.3),
            }),
        },
    } })
    panel.overlay = G.OVERLAY_MENU
end

mod.config_tab = function()
    local blocker = edit_blocker(get_api())
    return {
        n = G.UIT.ROOT, config = { align = 'cm', colour = G.C.CLEAR },
        nodes = {
            blocker and row({text(blocker, 0.35)}) or
                UIBox_button({ label = {'Edit server settings'}, button = 'community_server_open', minw = 5 }),
        },
    }
end

local function dismiss_input()
    if not editor then return end
    editor.composition = ''
    editor.display = editor.value
    stop_input()
    refresh_fields()
end

input.install(function()
    if panel and G.OVERLAY_MENU == panel.overlay then return editor end
end, dismiss_input, dismiss_input)

local update = love.update
love.update = function(dt, ...)
    local result = update(dt, ...)
    if panel and G.OVERLAY_MENU ~= panel.overlay then
        stop_input()
        panel = nil
    elseif editor then
        refresh_fields()
        if editor.message ~= nil then
            panel.message = editor.message
            editor.message = nil
        end
    end
    return result
end
