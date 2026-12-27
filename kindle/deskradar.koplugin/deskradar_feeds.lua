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

local Feeds = {
    -- "every" = ask on every nth update. OpenSky allows few requests a day, so it is asked less often.
    list = {
        { name = "adsb.fi", every = 1, url = "https://opendata.adsb.fi/api/v3/lat/%.4f/lon/%.4f/dist/%d" },
        { name = "adsb.lol", every = 1, url = "https://api.adsb.lol/v2/lat/%.4f/lon/%.4f/dist/%d" },
        { name = "airplanes.live", every = 1, url = "https://api.airplanes.live/v2/point/%.4f/%.4f/%d" },
        { name = "OpenSky", every = 4, opensky = true },
    },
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

-- readsb-style answers: adsb.fi, adsb.lol, airplanes.live
local function readAdsb(data, now)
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
                vs = num(a.baro_rate) or num(a.geom_rate) or 0, at = now - (num(a.seen_pos) or 0), ttl = 150,
            }
        end
    end
    return list
end

local function readOpenSky(data, now)
    local list = {}
    if type(data.states) ~= "table" then return list end
    local server = num(data.time) or now -- the Kindle's own clock may be wrong
    for _, s in ipairs(data.states) do
        if num(s[6]) and num(s[7]) and type(s[1]) == "string" then
            local alt = num(s[8]) or num(s[14])
            local call = str(s[2])
            list[#list + 1] = {
                hex = s[1]:lower(), call = call ~= "" and call or s[1], kind = "",
                lat = s[7], lon = s[6], ground = s[9] == true,
                alt = alt and math.floor(alt * 3.28084 / 25 + 0.5) * 25, gs = (num(s[10]) or 0) * 1.94384, trk = num(s[11]) or 0,
                vs = math.floor((num(s[12]) or 0) * 196.85 + 0.5), at = now - math.max(0, server - (num(s[4]) or server)), ttl = 330,
            }
        end
    end
    return list
end

-- Merges fresh positions into "planes" (by aircraft address). "round" counts updates, from 0.
function Feeds:update(planes, lat, lon, range, round)
    local any = false
    for _, f in ipairs(self.list) do
        if round % f.every == 0 then
            local url
            local dist = math.min(250, math.ceil(range * 1.15))
            if f.opensky then
                local dy = dist / 60
                local dx = dy / math.max(0.1, math.cos(math.rad(lat)))
                url = string.format("https://opensky-network.org/api/states/all?lamin=%.3f&lomin=%.3f&lamax=%.3f&lomax=%.3f",
                    lat - dy, lon - dx, lat + dy, lon + dx)
            else
                url = string.format(f.url, lat, lon, dist)
            end
            local data, err = get(url)
            local now = os.time()
            f.count, f.err = nil, err
            if data then
                any = true
                local list = f.opensky and readOpenSky(data, now) or readAdsb(data, now)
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
