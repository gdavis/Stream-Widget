local obs = obslua

local SOURCE_NAME = "Stream Widget Overlay"
local WINDOW_NAME = "[Stream Widget] Overlay"
local WINDOW_FILE = os.getenv("HOME") .. "/Library/Application Support/Stream Widget/overlay-window"
local MAX_ATTEMPTS = 10

local script_settings
local source_name = ""
local handled
local attempted
local attempts = 0

local function read_window()
    local file = io.open(WINDOW_FILE, "r")
    if not file then return end
    local contents = file:read("*a")
    file:close()
    return contents, tonumber(contents:match("^%d+"))
end

-- reading the properties makes OBS refresh the window list it captures from
local function point_source(source, window)
    local properties = obs.obs_source_properties(source)
    if not properties then return false end

    local list = obs.obs_properties_get(properties, "window")
    local found = false
    for index = 0, tonumber(obs.obs_property_list_item_count(list)) - 1 do
        if tonumber(obs.obs_property_list_item_int(list, index)) == window
            and obs.obs_property_list_item_name(list, index) == WINDOW_NAME then
            found = true
            break
        end
    end

    if found then
        local settings = obs.obs_source_get_settings(source)
        local current = tonumber(obs.obs_data_get_int(settings, "window"))
        obs.obs_data_release(settings)

        local restart = obs.obs_properties_get(properties, "reactivate_capture")
        if current ~= window then
            local update = obs.obs_data_create()
            obs.obs_data_set_int(update, "type", 1)
            obs.obs_data_set_int(update, "window", window)
            obs.obs_source_update(source, update)
            obs.obs_data_release(update)
        elseif obs.obs_property_enabled(restart) then
            obs.obs_property_button_clicked(restart, source)
        end
    end

    obs.obs_properties_destroy(properties)
    return found
end

local function check_window()
    local contents, window = read_window()
    if not window or contents == handled then return end

    local source = obs.obs_get_source_by_name(source_name)
    if not source then return end

    if contents ~= attempted then
        attempted = contents
        attempts = 0
    end
    attempts = attempts + 1

    if point_source(source, window) then
        handled = contents
        obs.script_log(obs.LOG_INFO, "Capturing overlay window " .. window)
    elseif attempts == MAX_ATTEMPTS then
        handled = contents
        obs.script_log(obs.LOG_WARNING, "Couldn't find the overlay window. Show the widget again to retry.")
    end
    obs.obs_source_release(source)
end

local function add_overlay()
    local current = obs.obs_frontend_get_current_scene()
    if not current then return false end
    local scene = obs.obs_scene_from_source(current)

    local source = obs.obs_get_source_by_name(SOURCE_NAME)
    if not source then
        local settings = obs.obs_data_create()
        obs.obs_data_set_int(settings, "type", 1)
        obs.obs_data_set_bool(settings, "show_cursor", false)
        obs.obs_data_set_bool(settings, "show_hidden_windows", true)
        source = obs.obs_source_create("screen_capture", SOURCE_NAME, settings, nil)
        obs.obs_data_release(settings)
    end

    if source then
        if not obs.obs_scene_find_source(scene, SOURCE_NAME) then
            obs.obs_scene_add(scene, source)
        end
        obs.obs_source_release(source)
        source_name = SOURCE_NAME
        obs.obs_data_set_string(script_settings, "source", SOURCE_NAME)
        handled = nil
        attempted = nil
    end
    obs.obs_source_release(current)
    return true
end

function script_description()
    return "Keeps OBS pointed at the Stream Widget overlay when Stream Widget restarts."
end

function script_properties()
    local properties = obs.obs_properties_create()
    obs.obs_properties_add_button(properties, "add_overlay", "Add Overlay to Scene", add_overlay)

    local list = obs.obs_properties_add_list(
        properties, "source", "Overlay source", obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING)
    obs.obs_property_list_add_string(list, "None", "")
    local sources = obs.obs_enum_sources()
    for _, source in ipairs(sources or {}) do
        if obs.obs_source_get_unversioned_id(source) == "screen_capture" then
            local settings = obs.obs_source_get_settings(source)
            if tonumber(obs.obs_data_get_int(settings, "type")) == 1 then
                local name = obs.obs_source_get_name(source)
                obs.obs_property_list_add_string(list, name, name)
            end
            obs.obs_data_release(settings)
        end
    end
    obs.source_list_release(sources)
    return properties
end

function script_update(settings)
    script_settings = settings
    source_name = obs.obs_data_get_string(settings, "source")
    handled = nil
    attempted = nil
end

function script_load()
    obs.timer_add(check_window, 1000)
end
