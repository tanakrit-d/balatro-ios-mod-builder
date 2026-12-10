-- Route native text events only while a mod's editor owns the keyboard.
local utf8 = require('utf8')
local input = {}

function input.refresh(editor)
    editor.display = editor.value:sub(1, editor.cursor) .. '|'
        .. editor.composition .. editor.value:sub(editor.cursor + 1)
end

function input.focus()
    local w, h = love.graphics.getDimensions()
    -- Keep the top-aligned editor visible above the landscape keyboard.
    love.keyboard.setTextInput(true, 0, 0, w, math.floor(h * 0.35))
end

function input.start(editor)
    editor.text_input = love.keyboard.hasTextInput()
    editor.key_repeat = love.keyboard.hasKeyRepeat()
    G.CONTROLLER.text_input_hook = nil
    love.keyboard.setKeyRepeat(true)
    input.focus()
end

function input.stop(editor)
    love.keyboard.setTextInput(editor.text_input)
    love.keyboard.setKeyRepeat(editor.key_repeat)
end

function input.install(get_editor, cancel, done)
    local textinput = love.textinput
    love.textinput = function(text)
        local editor = get_editor()
        if not editor then
            if textinput then return textinput(text) end
            return
        end
        text = text:gsub('%c', '')
        if not utf8.len(text) then return end
        local value = editor.value:sub(1, editor.cursor) .. text .. editor.value:sub(editor.cursor + 1)
        -- Check before insertion so a multibyte character is never split.
        if #value > editor.limit then
            editor.message = editor.limit_message
            return
        end
        editor.value = value
        editor.cursor = editor.cursor + #text
        editor.composition = ''
        editor.message = editor.input_message or ''
        input.refresh(editor)
    end

    local textedited = love.textedited
    love.textedited = function(text, start, length)
        local editor = get_editor()
        if not editor then
            if textedited then return textedited(text, start, length) end
            return
        end
        editor.composition = text
        input.refresh(editor)
    end

    local keypressed = love.keypressed
    love.keypressed = function(key, ...)
        local editor = get_editor()
        if not editor then
            if keypressed then return keypressed(key, ...) end
            return
        end
        if key == 'escape' then return cancel() end
        if key == 'return' or key == 'kpenter' then
            if done then return done() end
            love.keyboard.setTextInput(false)
            return
        end
        if editor.composition ~= '' then return end
        local value, cursor = editor.value, editor.cursor
        if key == 'backspace' and cursor > 0 then
            local previous = utf8.offset(value, -1, cursor + 1)
            editor.value = value:sub(1, previous - 1) .. value:sub(cursor + 1)
            editor.cursor = previous - 1
        elseif key == 'delete' and cursor < #value then
            local following = utf8.offset(value, 2, cursor + 1) or (#value + 1)
            editor.value = value:sub(1, cursor) .. value:sub(following)
        elseif key == 'left' and cursor > 0 then
            editor.cursor = utf8.offset(value, -1, cursor + 1) - 1
        elseif key == 'right' and cursor < #value then
            editor.cursor = (utf8.offset(value, 2, cursor + 1) or (#value + 1)) - 1
        elseif key == 'home' then
            editor.cursor = 0
        elseif key == 'end' then
            editor.cursor = #value
        end
        input.refresh(editor)
    end

    local focus = love.focus
    love.focus = function(focused)
        if get_editor() and not focused then love.keyboard.setTextInput(false) end
        if focus then return focus(focused) end
    end
end

return input
