-- Copyright (C) 2026 uppalm27-eng
-- SPDX-License-Identifier: AGPL-3.0-only
-- A hobby project for personal and experimental use. Not intended for commercial use, and not for navigation.
-- Provided as is, without warranty. See LICENSE and DISCLAIMER.md at https://github.com/uppalm27-eng/desk-radar

-- Asks the free ADS-B feeds for aircraft and merges the answers.
local http = require("socket.http")
local ltn12 = require("ltn12")
local rapidjson = require("rapidjson")
local socket = require("socket")
local socketutil = require("socketutil")

-- Only feeds whose published terms allow a free, personal, non-commercial app like this one.
-- Read a feed's terms before adding it. "every" = ask on every nth update: adsb.lol allows 500 requests a day.
local Feeds = {
    list = {
        { name = "adsb.fi", every = 1, ttl = 150, url = "https://opendata.adsb.fi/api/v3/lat/%.4f/lon/%.4f/dist/%d" },
        { name = "adsb.lol", every = 4, ttl = 300, url = "https://api.adsb.lol/v2/lat/%.4f/lon/%.4f/dist/%d" },
    },
    credit = "Data: adsb.fi and adsb.lol (ODbL 1.0)",
}

local function num(v) return type(v) == "number" and v or nil end
local function str(v) return type(v) == "string" and (v:gsub("^%s+", ""):gsub("%s+$", "")) or "" end

local function get(url)
    local out = {}
    socketutil:set_timeout(6, 15)
    local ok, code = pcall(function()
        return (socket.skip(1, http.request{
            url = url,
            headers = { ["Accept-Encoding"] = "identity", ["Accept"] = "application/json" },
            sink = socketutil.table_sink(out),
        }))
    end)
    socketutil:reset_timeout()
    if not ok or code ~= 200 then
        return nil, type(code) == "number" and tostring(code) or "no answer"
    end
    local data = rapidjson.decode(table.concat(out))
    if type(data) ~= "table" then return nil, "bad answer" end
    return data
end

local function readAdsb(data, now, ttl)
    local list = {}
    local src = type(data.ac) == "table" and data.ac or type(data.aircraft) == "table" and data.aircraft or {}
    for _, a in ipairs(src) do
        if num(a.lat) and num(a.lon) and type(a.hex) == "string" then
            local reg = str(a.r)
            local call = str(a.flight)
            list[#list + 1] = {
                hex = a.hex:lower(), call = call ~= "" and call or reg ~= "" and reg or a.hex, kind = str(a.t),
                lat = a.lat, lon = a.lon, ground = a.alt_baro == "ground",
                alt = num(a.alt_baro) or num(a.alt_geom), gs = num(a.gs) or 0, trk = num(a.track) or num(a.true_heading) or 0,
                vs = num(a.baro_rate) or num(a.geom_rate) or 0, at = now - (num(a.seen_pos) or 0), ttl = ttl,
            }
        end
    end
    return list
end

-- Merges fresh positions into "planes" (by aircraft address). "round" counts updates, from 0.
function Feeds:update(planes, lat, lon, range, round)
    local any = false
    for _, f in ipairs(self.list) do
        if round % f.every == 0 and round >= (f.wait or 0) then
            local url = string.format(f.url, lat, lon, math.min(250, math.ceil(range * 1.15)))
            local data, err = get(url)
            local now = os.time()
            f.count, f.err = nil, err
            -- Leave a feed alone for longer each time it refuses or fails.
            f.fails = data and 0 or (f.fails or 0) + 1
            f.wait = round + (err == "429" and 30 or f.fails > 1 and math.min(30, 2 ^ f.fails) or 0)
            if data then
                any = true
                local list = readAdsb(data, now, f.ttl)
                f.count = #list
                for _, p in ipairs(list) do
                    local old = planes[p.hex]
                    if not old or p.at >= old.at then
                        if old and p.kind == "" then p.kind = old.kind end
                        planes[p.hex] = p
                    end
                end
            end
        end
    end
    local now = os.time()
    for hex, p in pairs(planes) do
        if now - p.at > p.ttl or p.at - now > 600 then planes[hex] = nil end
    end
    return any
end

function Feeds:summary()
    local parts = {}
    for _, f in ipairs(self.list) do
        parts[#parts + 1] = f.name .. " " .. (f.count and tostring(f.count) or f.err or "-")
    end
    return table.concat(parts, "   ")
end

return Feeds
