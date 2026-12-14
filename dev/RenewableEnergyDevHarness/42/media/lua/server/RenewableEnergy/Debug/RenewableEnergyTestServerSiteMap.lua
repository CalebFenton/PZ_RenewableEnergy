-- The authority's half of the check that the map's solar sites make sense where they stand: what
-- the metagrid says of each spot, read without loading it.

local Sprites = require "RenewableEnergy/Sprites"
require "PZHarness/ServerChecks"
local GasKit = require "RenewableEnergy/GasLine/GasKit"
local Gasifier = require "RenewableEnergy/WoodGas/Gasifier"
local SolarSites = require "RenewableEnergy/World/SolarSites"
local PowerBank = require "RenewableEnergy/PowerBank/PowerBank"

local function indoors(metaGrid, x, y, z)
    return metaGrid:getRoomAt(x, y, z) ~= nil
end

-- A spot's check that it stands in a room, saying `why` not.
local function inRoom(why)
    return function(expect, metaGrid, where, spot)
        expect(indoors(metaGrid, spot.x, spot.y, spot.z), where .. why)
    end
end

-- What each kind of spot (SolarSites.spotsOf) needs of the map, recorded as what is wrong: banks in
-- a room (banks only work indoors), panels outdoors, wall panels on a building, its wall or the
-- railing of its catwalk (a building's unroofed part: IsoMetaGrid.getBuildingAt's empty-outside
-- rooms), garden lights and a pamphlet at a building, arrow boards outdoors with a facing, a wind
-- charger outdoors within reach of its bank in a room, a gas source and its generator outdoors on
-- the same level, the generator beside a gasifier or within a digester's hose reach.
local SPOT_SENSE = {
    panel = function(expect, metaGrid, where, spot)
        local fields = spot.fields
        local kindOf = Sprites.kindOf(SolarSites.mountSprite(fields.mount, fields.facing))
        expect(kindOf == "flat" or kindOf == "wall" or kindOf == "rack", where .. " names no mount tile")
        expect(not indoors(metaGrid, spot.x, spot.y, spot.z), where .. " is indoors")
        if fields.mount == "wallMetal" then
            expect(metaGrid:getBuildingAt(spot.x, spot.y - 1, spot.z) ~= nil, where .. " hangs on no building")
        end
    end,
    bank = inRoom(" is in no room"),
    gardenLights = inRoom(" is at no building"),
    pamphlet = inRoom(" is in no building"),
    arrowBoard = function(expect, metaGrid, where, spot)
        expect(not indoors(metaGrid, spot.x, spot.y, spot.z) and IsoDirections[spot.fields.facing] ~= nil,
            where .. " is indoors or faces nowhere")
    end,
    windCharger = function(expect, metaGrid, where, spot)
        local bank = spot.fields
        expect(not indoors(metaGrid, spot.x, spot.y, spot.z), where .. " is indoors")
        if expect(indoors(metaGrid, bank.toX, bank.toY, bank.toZ), where .. ": its bank is in no room") then
            expect(PowerBank.inSourceReach({ x = bank.toX, y = bank.toY, z = bank.toZ }, spot.x, spot.y, spot.z),
                where .. " is out of its bank's reach")
        end
    end,
    gasLine = function(expect, metaGrid, where, spot)
        local fields = spot.fields
        expect(not indoors(metaGrid, spot.x, spot.y, spot.z), where .. " is indoors")
        expect(not indoors(metaGrid, fields.toX, fields.toY, fields.toZ), where .. ": its generator is indoors")
        local sameLevel = spot.z == fields.toZ
        if fields.source == "gasifier" then
            expect(sameLevel and Gasifier.sideOf(fields.toX, fields.toY, spot.x, spot.y) ~= nil,
                where .. ": its generator isn't beside its gasifier")
        else
            expect(sameLevel and IsoUtils.DistanceTo(fields.toX, fields.toY, spot.x, spot.y) <= GasKit.REACH,
                where .. ": its generator is out of its " .. fields.source .. "'s reach")
        end
    end,
}

-- Every site's spots make sense on the map as SPOT_SENSE says; each site has a unique name, a known
-- kind, every spot its kind uses, as many panel spots as the kind may place and no arrow board spot
-- its kind never places. Every name a world that rolled all sites at once stands for is a site's,
-- since a renamed site would be rolled again in such worlds.
PZHarness.checkHandler("sitesPlacedSensibly", function(expect, _, expectEqual)
    local metaGrid = getWorld():getMetaGrid()
    local sites = SolarSites.sites()
    expect(#sites > 0, "this map has no solar sites")
    local names = {}
    for _, site in ipairs(sites) do
        expect(not names[site.name], "two sites are named " .. tostring(site.name))
        names[site.name] = true
        local kind = SolarSites.KINDS[site.kind]
        local ok, panels, others = false, nil, nil
        if expect(kind ~= nil, site.name .. " is of no known kind " .. tostring(site.kind)) then
            ok, panels, others = pcall(SolarSites.spotsOf, site)
            expect(ok, site.name .. " lacks a spot its kind uses: " .. tostring(panels))
        end
        if ok then
            local count = #(site.panels or {})
            if kind.panels then
                expect(count >= kind.panels.min and count <= kind.panels.max, string.format(
                    "%s has %d panel spots, its kind places %d to %d", site.name, count, kind.panels.min, kind.panels.max))
            else
                expectEqual(site.name .. "'s panel spots, which its kind never places", count, 0)
            end
            expect(kind.arrowBoard or site.arrowBoard == nil, site.name .. " has an arrow board spot its kind never places")
            for _, list in ipairs({ panels, others }) do
                for _, spot in ipairs(list) do
                    local what = spot.fields.what
                    local where = site.name .. "'s " .. what .. " spot at " .. spot.x .. "," .. spot.y .. "," .. spot.z
                    if expect(SPOT_SENSE[what] ~= nil, "no check for " .. where) then
                        SPOT_SENSE[what](expect, metaGrid, where, spot)
                    end
                end
            end
        end
    end
    for _, name in ipairs(SolarSites.ROLLED_AT_ONCE) do
        expect(names[name], "a world that rolled every site at once stands for " .. name .. ", which is no site")
    end
end)
