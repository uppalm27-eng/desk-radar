-- Copyright (C) 2026 uppalm27-eng
-- SPDX-License-Identifier: AGPL-3.0-only
-- A hobby project for personal and experimental use. Not intended for commercial use, and not for navigation.
-- Provided as is, without warranty. See LICENSE and DISCLAIMER.md at https://github.com/uppalm27-eng/desk-radar

-- The full-screen radar: drawing, touch, and the update timer.
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Feeds = require("deskradar_feeds")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local NetworkMgr = require("ui/network/manager")
local PluginShare = require("pluginshare")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local Places = require("deskradar_places")
local Screen = Device.screen

local floor, sin, cos, rad = math.floor, math.sin, math.cos, math.rad
local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local GRAY, DARK = Blitbuffer.gray(0.35), Blitbuffer.gray(0.7) -- share of black
local RANGES = { 5, 10, 25, 50, 100 }
local PLANE = { {0,-10}, {1.6,-7}, {1.6,-3.5}, {10,3}, {10,5.2}, {1.6,2.6}, {1.2,7}, {4,9.4}, {4,11}, {0,10},
    {-4,11}, {-4,9.4}, {-1.2,7}, {-1.6,2.6}, {-10,5.2}, {-10,3}, {-1.6,-3.5}, {-1.6,-7} }

local RadarView = InputContainer:extend{
    name = "deskradar_view",
    covers_fullscreen = true,
    conf = nil,        -- { lat, lon, name, range, every }
    save = nil,        -- function(): keeps conf
    ask_place = nil,   -- function(view): opens the place dialog
}

function RadarView:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.planes, self.round, self.paints, self.buttons = {}, 0, 0, {}
    for _, f in ipairs(Feeds.list) do f.wait = 0 end
    self.status = "Contacting the flight feeds"
    if Device:hasKeys() then
        self.key_events.Close = { { Device.input.group.Back } }
        self.key_events.ZoomOut = { { Device.input.group.PgFwd } }
        self.key_events.ZoomIn = { { Device.input.group.PgBack } }
    end
    if Device:isTouchDevice() then
        self.ges_events.Tap = { GestureRange:new{ ges = "tap", range = function() return self.dimen end } }
    end
    self.tick = function() self:update() end
end

function RadarView:getSize() return self.dimen end

-- ---------- Timer and feeds ----------
function RadarView:onShow()
    self:stayAwake(true)
    self:refresh("full")
    self:restart()
    return true
end

function RadarView:restart()
    UIManager:unschedule(self.tick)
    NetworkMgr:runWhenOnline(function()
        if not self.closed then
            UIManager:unschedule(self.tick)
            UIManager:scheduleIn(0.5, self.tick)
        end
    end)
end

function RadarView:update()
    if self.closed then return end
    if NetworkMgr:isConnected() then
        local ok, any = pcall(Feeds.update, Feeds, self.planes, self.conf.lat, self.conf.lon, self.conf.range, self.round)
        self.round = self.round + 1
        if ok and any then
            self.updated = os.time()
            self.status = nil
        else
            self.status = "No feed answered. Trying again soon."
        end
    else
        self.status = "Wi-Fi is off. Turn it on, then tap Update."
    end
    self:refresh()
    UIManager:unschedule(self.tick)
    UIManager:scheduleIn(self.conf.every, self.tick)
end

function RadarView:refresh(mode)
    self.paints = self.paints + 1
    -- A full flash now and then clears the ghosts that e-ink leaves behind.
    if self.paints % 12 == 0 then mode = "full" end
    UIManager:setDirty(self, mode or "ui", self.dimen)
end

function RadarView:stayAwake(on)
    if on == self.awake then return end
    self.awake = on
    if Device:isKindle() then
        if on or not PluginShare.keepalive then
            os.execute("lipc-set-prop com.lab126.powerd preventScreenSaver " .. (on and 1 or 0))
        end
    else
        PluginShare.pause_auto_suspend = on
    end
    if on then UIManager:preventStandby() else UIManager:allowStandby() end
end

function RadarView:onSuspend() UIManager:unschedule(self.tick) end
function RadarView:onResume() self:restart() end

function RadarView:onCloseWidget()
    self.closed = true
    UIManager:unschedule(self.tick)
    self:stayAwake(false)
    UIManager:setDirty(nil, "full")
end

function RadarView:onClose()
    UIManager:close(self)
    return true
end

-- ---------- Controls ----------
function RadarView:zoom(step)
    local i = 3
    for n, r in ipairs(RANGES) do if r == self.conf.range then i = n end end
    local new = RANGES[math.max(1, math.min(#RANGES, i + step))]
    if new ~= self.conf.range then
        self.conf.range = new
        self.save()
        self:refresh()
        UIManager:unschedule(self.tick)
        UIManager:scheduleIn(2, self.tick)
    end
    return true
end
function RadarView:onZoomOut() return self:zoom(1) end
function RadarView:onZoomIn() return self:zoom(-1) end

function RadarView:moved() -- after a new place is chosen
    self.planes, self.round = {}, 0
    for _, f in ipairs(Feeds.list) do f.wait = 0 end
    self.status = "Contacting the flight feeds"
    self:refresh("full")
    self:restart()
end

function RadarView:onTap(_, ges)
    for _, b in ipairs(self.buttons) do
        if ges.pos.x >= b.x and ges.pos.x < b.x + b.w and ges.pos.y >= b.y and ges.pos.y < b.y + b.h then
            b.action()
            return true
        end
    end
    return true
end

-- ---------- Drawing ----------
local function polygon(bb, pts, color)
    local top, bottom = math.huge, -math.huge
    for _, p in ipairs(pts) do top, bottom = math.min(top, p[2]), math.max(bottom, p[2]) end
    top, bottom = math.max(0, floor(top)), math.min(bb:getHeight() - 1, math.ceil(bottom))
    for y = top, bottom do
        local xs, yc = {}, y + 0.5
        for i = 1, #pts do
            local a, b = pts[i], pts[i % #pts + 1]
            if (a[2] <= yc) ~= (b[2] <= yc) then
                xs[#xs + 1] = a[1] + (yc - a[2]) / (b[2] - a[2]) * (b[1] - a[1])
            end
        end
        table.sort(xs)
        for i = 1, #xs - 1, 2 do
            local x1, x2 = math.max(0, floor(xs[i] + 0.5)), math.min(bb:getWidth(), floor(xs[i + 1] + 0.5))
            bb:paintRect(x1, y, math.max(1, x2 - x1), 1, color)
        end
    end
end

local function line(bb, x1, y1, x2, y2, w, color)
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1 then return end
    local ox, oy = -dy / len * w / 2, dx / len * w / 2
    polygon(bb, { {x1 + ox, y1 + oy}, {x2 + ox, y2 + oy}, {x2 - ox, y2 - oy}, {x1 - ox, y1 - oy} }, color)
end

local function planeShape(cx, cy, trk, s)
    local c, n, pts = cos(rad(trk)), sin(rad(trk)), {}
    for i, p in ipairs(PLANE) do pts[i] = { cx + (p[1] * c - p[2] * n) * s, cy + (p[1] * n + p[2] * c) * s } end
    return pts
end

-- Draws text and returns its width. align: "left", "center" or "right"; y is the vertical middle.
local function text(bb, str, x, y, size, o)
    o = o or {}
    local t = TextWidget:new{ text = str, face = Font:getFace(o.bold and "tfont" or "cfont", size), fgcolor = o.color or BLACK, max_width = o.max }
    local d = t:getSize()
    if o.align == "center" then x = x - d.w / 2 elseif o.align == "right" then x = x - d.w end
    x, y = floor(x), floor(y - d.h / 2)
    if o.back and not o.measure then bb:paintRect(x - 3, y, d.w + 6, d.h, WHITE) end
    if not o.measure then t:paintTo(bb, x, y) end
    t:free()
    return d.w, d.h, x, y
end

local function hits(boxes, b)
    for _, o in ipairs(boxes) do
        if b[1] < o[3] and b[3] > o[1] and b[2] < o[4] and b[4] > o[2] then return true end
    end
    return false
end

function RadarView:toXY(lat, lon) -- nautical miles east and north of the centre
    local dlon = (lon - self.conf.lon + 540) % 360 - 180
    return dlon * 60 * cos(rad((lat + self.conf.lat) / 2)), (lat - self.conf.lat) * 60
end

local function thousands(n)
    local s = tostring(floor(n + 0.5))
    return (s:reverse():gsub("(%d%d%d)(%d)", "%1,%2"):reverse())
end

local function height(p)
    if p.ground then return "On ground" end
    return p.alt and thousands(p.alt) .. " ft" or "No height"
end

function RadarView:visible()
    local now, list = os.time(), {}
    for _, p in pairs(self.planes) do
        local x, y = self:toXY(p.lat, p.lon)
        local nm = p.ground and 0 or p.gs * math.max(0, math.min(120, now - p.at)) / 3600 -- carry forward to now
        p.x, p.y = x + sin(rad(p.trk)) * nm, y + cos(rad(p.trk)) * nm
        p.nm = math.sqrt(p.x * p.x + p.y * p.y)
        if p.nm <= self.conf.range then list[#list + 1] = p end
    end
    table.sort(list, function(a, b) return a.nm < b.nm end)
    return list
end

function RadarView:drawDial(bb, cx, cy, R, list)
    local k, u = R / self.conf.range, Screen:scaleBySize(1)
    local boxes = {}
    bb:paintCircle(cx, cy, R, BLACK, 4 * u)
    for i = 1, 3 do bb:paintCircle(cx, cy, floor(R * i / 4), GRAY, math.max(1, u)) end
    bb:paintRect(cx - R, cy, 2 * R, math.max(1, u), GRAY)
    bb:paintRect(cx, cy - R, math.max(1, u), 2 * R, GRAY)
    for a = 0, 350, 10 do
        local s, c, inner = sin(rad(a)), cos(rad(a)), R - (a % 30 == 0 and 14 or 8) * u
        line(bb, cx + s * inner, cy - c * inner, cx + s * (R - 2 * u), cy - c * (R - 2 * u), 1.5 * u, BLACK)
    end
    local e = R - 28 * u
    for _, d in ipairs{ {"N", 0, -1}, {"E", 1, 0}, {"S", 0, 1}, {"W", -1, 0} } do
        local w, h, x, y = text(bb, d[1], cx + d[2] * e, cy + d[3] * e, 20, { align = "center", bold = true, back = true })
        boxes[#boxes + 1] = { x, y, x + w, y + h }
    end
    for i = 1, 3 do
        local n = self.conf.range * i / 4
        local label = (n % 1 == 0 and "%d" or n * 2 % 1 == 0 and "%.1f" or "%.2f"):format(n) .. (i == 3 and " NM" or "")
        local w, h, x, y = text(bb, label, cx + 5 * u, cy - R * i / 4, 12, { color = DARK, back = true })
        boxes[#boxes + 1] = { x, y, x + w, y + h }
    end
    polygon(bb, { {cx, cy - 5 * u}, {cx + 5 * u, cy}, {cx, cy + 5 * u}, {cx - 5 * u, cy} }, BLACK)
    boxes[#boxes + 1] = { cx - 8 * u, cy - 8 * u, cx + 8 * u, cy + 8 * u }

    local s = 1.15 * u
    for _, p in ipairs(list) do
        p.px, p.py = cx + p.x * k, cy - p.y * k
        boxes[#boxes + 1] = { p.px - 11 * s, p.py - 11 * s, p.px + 11 * s, p.py + 11 * s }
    end
    -- Labels for the closest aircraft: beside the plane, wherever there is room.
    local function label(str, x, y, gap, size, o)
        o.measure = true
        local w, h = text(bb, str, x, y, size, o)
        o.measure = nil
        for _, side in ipairs{ {gap, -h / 2}, {-gap - w, -h / 2}, {-w / 2, gap}, {-w / 2, -gap - h} } do
            local b = { x + side[1], y + side[2], x + side[1] + w, y + side[2] + h }
            local fx, fy = math.max(math.abs(b[1] - cx), math.abs(b[3] - cx)), math.max(math.abs(b[2] - cy), math.abs(b[4] - cy))
            if fx * fx + fy * fy < (R - 6 * u) ^ 2 and not hits(boxes, b) then
                boxes[#boxes + 1] = b
                text(bb, str, b[1], y + side[2] + h / 2, size, o)
                return true
            end
        end
    end
    for i = 1, math.min(#list, 14) do
        label(list[i].call, list[i].px, list[i].py, 13 * s, 14, { bold = true, back = true })
    end
    local function place(name, lat, lon, square)
        local x, y = self:toXY(lat, lon)
        if x * x + y * y > (self.conf.range * 0.92) ^ 2 or x * x + y * y < (self.conf.range * 0.05) ^ 2 then return end
        local px, py = floor(cx + x * k), floor(cy - y * k)
        local dot = { px - 3 * u, py - 3 * u, px + 3 * u, py + 3 * u }
        if hits(boxes, dot) then return end
        if label(name, px, py, 6 * u, 12, { color = DARK, back = true }) then
            boxes[#boxes + 1] = dot
            local r = square and 3 * u or 2 * u
            bb:paintRect(px - r, py - r, 2 * r, 2 * r, DARK)
            return true
        end
    end
    local n = 0
    for _, a in ipairs(Places.airports) do
        if n < 8 and place(a[1], a[3], a[4], true) then n = n + 1 end
    end
    n = 0
    for _, t in ipairs(Places.towns) do
        if n >= 9 then break end
        if place(t[1], t[2], t[3]) then n = n + 1 end
    end
    for i = #list, 1, -1 do -- closest on top, with a white edge so planes stay clear of the lines
        local p = list[i]
        polygon(bb, planeShape(p.px, p.py, p.trk, s * 1.35), WHITE)
        polygon(bb, planeShape(p.px, p.py, p.trk, s), p.ground and DARK or BLACK)
    end
end

function RadarView:paintTo(bb, x, y)
    local W, H = Screen:getWidth(), Screen:getHeight()
    self.dimen.w, self.dimen.h = W, H
    local u = Screen:scaleBySize(1)
    local m = Screen:scaleBySize(16)
    bb:paintRect(x, y, W, H, WHITE)
    local list = self:visible()

    local bar = Screen:scaleBySize(54)
    local wide = W > H
    local colW = wide and W - (H - bar) or W          -- width of the text column
    local colX = wide and W - colW or 0
    local head = Screen:scaleBySize(58)
    local R = wide and floor((H - bar) / 2 - m) or floor(math.min(W / 2 - m, (H - head - bar) * 0.33))
    local cx = wide and floor((W - colW) / 2) or floor(W / 2)
    local cy = wide and floor((H - bar) / 2) or head + R + floor(m / 2)

    -- Title
    local count = #list == 1 and "1 aircraft" or #list .. " aircraft"
    local w = text(bb, count, W - m, head / 2, 18, { align = "right" })
    text(bb, self.conf.name, colX + m, head / 2, 26, { bold = true, max = colW - w - 3 * m })
    self:drawDial(bb, cx, cy, R, list)

    -- Closest aircraft
    local ty = (wide and head or cy + R + m) + 0
    local bottom = H - bar
    local row = Screen:scaleBySize(34)
    local foot = Screen:scaleBySize(46)
    if #list == 0 then
        text(bb, self.status or "No aircraft in range right now.", colX + m, ty + row / 2, 17, { max = colW - 2 * m })
    end
    for i, p in ipairs(list) do
        if ty + row > bottom - foot then break end
        local mid = ty + row / 2
        local inner = colW - 2 * m
        text(bb, p.call, colX + m, mid, 18, { bold = true, max = inner * (wide and 0.38 or 0.3) })
        if not wide then text(bb, p.kind, colX + m + inner * 0.31, mid, 16, { max = inner * 0.15 }) end
        text(bb, height(p) .. (p.ground and "" or wide and "" or p.vs > 250 and " up" or p.vs < -250 and " down" or ""), colX + m + inner * (wide and 0.74 or 0.8), mid, wide and 14 or 16, { align = "right", max = inner * 0.36 })
        text(bb, ("%.1f NM"):format(p.nm), colX + W - colX - m, mid, wide and 14 or 16, { align = "right" })
        ty = ty + row
        bb:paintRect(colX + m, ty - 1, inner, 1, GRAY)
    end
    -- Where the numbers come from
    local when = self.updated and os.date("%H:%M", self.updated) or nil
    local note = #list > 0 and self.status or (when and "Updated " .. when .. ", then every " .. self.conf.every .. " seconds" or "")
    text(bb, note, colX + m, bottom - foot * 0.72, 13, { color = DARK, max = colW - 2 * m })
    text(bb, wide and Feeds:summary() or Feeds:summary() .. "   " .. Feeds.credit, colX + m, bottom - foot * 0.3, 12, { color = DARK, max = colW - 2 * m })

    -- Buttons
    self.buttons = {}
    local defs = {
        { "Closer", function() self:zoom(-1) end },
        { self.conf.range .. " NM", function() end },
        { "Wider", function() self:zoom(1) end },
        { "Place", function() self.ask_place(self) end },
        { "Update", function() self:restart() end },
        { "Close", function() self:onClose() end },
    }
    local bw = W / #defs
    bb:paintRect(0, H - bar, W, 2 * u, BLACK)
    for i, d in ipairs(defs) do
        local bx = floor((i - 1) * bw)
        if i > 1 then bb:paintRect(bx, H - bar, math.max(1, u), bar, GRAY) end
        text(bb, d[1], bx + bw / 2, H - bar / 2, 16, { align = "center", bold = i ~= 2, max = bw - 6 * u })
        self.buttons[i] = { x = bx, y = H - bar, w = bw, h = bar, action = d[2] }
    end
end

return RadarView
