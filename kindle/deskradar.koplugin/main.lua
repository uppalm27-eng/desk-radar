-- Copyright (C) 2026 uppalm27-eng
-- SPDX-License-Identifier: AGPL-3.0-only
-- A hobby project for personal and experimental use. Not intended for commercial use, and not for navigation.
-- Provided as is, without warranty. See LICENSE and DISCLAIMER.md at https://github.com/uppalm27-eng/desk-radar

--[[ Desk radar for KOReader.
Shows live aircraft around a place on a round radar, refreshed once a minute.
Install: copy the deskradar.koplugin folder into koreader/plugins, then restart KOReader.
Open it from the tools menu, More tools, Desk radar. ]]
local Dispatcher = require("dispatcher")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")

local KEY = "deskradar"
local DEFAULTS = { name = "Delhi", lat = 28.614, lon = 77.209, range = 25, every = 60 }

local DeskRadar = WidgetContainer:extend{ name = "deskradar", is_doc_only = false }

function DeskRadar:init()
    self.conf = G_reader_settings:readSetting(KEY) or {}
    for k, v in pairs(DEFAULTS) do if self.conf[k] == nil then self.conf[k] = v end end
    Dispatcher:registerAction("deskradar_show", { category = "none", event = "ShowDeskRadar", title = "Desk radar", general = true })
    self.ui.menu:registerToMainMenu(self)
end

function DeskRadar:save()
    G_reader_settings:saveSetting(KEY, self.conf)
end

function DeskRadar:addToMainMenu(menu_items)
    menu_items.desk_radar = {
        text = "Desk radar",
        sorting_hint = "more_tools",
        callback = function() self:onShowDeskRadar() end,
    }
end

function DeskRadar:onShowDeskRadar()
    local RadarView = require("deskradar_view")
    UIManager:show(RadarView:new{
        conf = self.conf,
        save = function() self:save() end,
        ask_place = function(view) self:askPlace(view) end,
    })
    return true
end

-- Finds "28.61, 77.21", an airport code or a town name.
function DeskRadar.find(query)
    local q = query:gsub("^%s+", ""):gsub("%s+$", ""):lower()
    if q == "" then return end
    local lat, lon = q:match("^(%-?%d+%.?%d*)[,%s]+(%-?%d+%.?%d*)$")
    lat, lon = tonumber(lat), tonumber(lon)
    if lat and lon then
        if math.abs(lat) <= 85 and math.abs(lon) <= 180 then
            return { name = ("%.3f, %.3f"):format(lat, lon), lat = lat, lon = lon }
        end
        return
    end
    local Places = require("deskradar_places")
    for _, a in ipairs(Places.airports) do
        if a[1]:lower() == q then return { name = a[2] .. " (" .. a[1] .. ")", lat = a[3], lon = a[4] } end
    end
    for _, exact in ipairs{ true, false } do
        for _, t in ipairs(Places.towns) do
            local n = t[1]:lower()
            if n == q or (not exact and n:sub(1, #q) == q) then return { name = t[1], lat = t[2], lon = t[3] } end
        end
    end
end

function DeskRadar:askPlace(view)
    local dialog
    dialog = InputDialog:new{
        title = "Centre the radar on",
        input = "",
        input_hint = "Gurugram, DEL, or 28.459, 77.027",
        buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Set", is_enter_default = true, callback = function()
                local p = DeskRadar.find(dialog:getInputText())
                if not p then
                    UIManager:show(InfoMessage:new{ text = "Not found. Try a bigger town nearby, an airport code, or latitude and longitude." })
                    return
                end
                UIManager:close(dialog)
                self.conf.name, self.conf.lat, self.conf.lon = p.name, p.lat, p.lon
                self:save()
                view:moved()
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

return DeskRadar
