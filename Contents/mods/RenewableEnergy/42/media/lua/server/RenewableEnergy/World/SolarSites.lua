-- The named sites (SolarSiteLocations.lua): solar, and the homestead power of wind farms, dairy
-- farms and preppers. A world rolls each site once, by its name, against the Solar Sites option,
-- picks which of its spots the site uses, and keeps each of them as a global object, which the
-- game saves and hands back when its chunk loads (SGlobalObjects.chunkLoaded). The object goes
-- down then, stocked, and the spot is forgotten, so nothing is ever placed twice. A spot whose
-- square no longer takes what it places, such as a tree grown or a player's things there, is kept
-- and tried again each time its chunk loads. A site added to the list later is rolled the first
-- time a world that lacks it loads.

if isClient() then return end

local Sprites = require "RenewableEnergy/Sprites"
local Specs = require "RenewableEnergy/Specs"
local PowerBank = require "RenewableEnergy/PowerBank/PowerBank"
local WorldSpawns = require "RenewableEnergy/World/WorldSpawns"
local Place = require "RenewableEnergy/World/Place"
local Finds = require "RenewableEnergy/Items/Finds"
local BuildingWatch = require "RenewableEnergy/World/BuildingWatch"
local GardenLights = require "RenewableEnergy/World/GardenLights"
local ArrowBoard = require "RenewableEnergy/ArrowBoard/Trailer"
local RuralFinds = require "RenewableEnergy/World/RuralFinds"
local Sources = require "RenewableEnergy/PowerBank/Sources"
local SourceSite = require "RenewableEnergy/PowerBank/SourceSite"
local GasLines = require "RenewableEnergy/GasLine/GasLines"
local LOCATIONS = require "RenewableEnergy/World/SolarSiteLocations"
local Chance = require "cf_commonlib/Chance"
local Squares = require "cf_commonlib/Squares"

local SolarSites = {}

SolarSites.SYSTEM_NAME = "RenewableEnergySolarSites"

-- What each kind of site puts at its spots: how many of its panel spots it uses, how many
-- modules each panel holds (a mount's full load if not given), the BANK_STOCK of its bank,
-- whether its house gets garden lights, and whether it has an arrow board on the road. A
-- homestead kind has a RuralFinds find, worn as the countryside leaves one: `wind`, a wind charger
-- wired to a bank of that BANK_STOCK; `gas`, a gas source of that find piped to a generator with
-- the Gas Conversion Kit; and `pamphlet`, a FEMA pamphlet in a container of its house.
SolarSites.KINDS = {
    stockTank = { panels = { min = 1, max = 1 }, modules = { min = 1, max = 2 } },
    farmRoof = { panels = { min = 3, max = 4 }, bank = "farmHouse", gardenLights = true },
    camper = { panels = { min = 2, max = 2 }, bank = "camper" },
    relay = { panels = { min = 2, max = 2 }, bank = "relay" },
    powerYard = { bank = "powerYard" },
    ranger = { panels = { min = 2, max = 4 }, bank = "ranger" },
    roadWorks = { arrowBoard = true },
    checkpoint = { arrowBoard = true },
    windFarm = { wind = "windFarm" },
    homestead = { gas = "digester" },
    prepper = { gas = "gasifier", pamphlet = true },
}

-- A homestead's generator: run down, its condition from min to max, and a little petrol left in
-- its tank, in litres.
SolarSites.GENERATOR = { condition = { min = 25, max = 50 }, fuel = { min = 0.5, max = 2 } }

-- The sites a world that saved `rolled` as true stands for: it rolled every site at once. A
-- development save from before the Louisville checkpoints were listed counts them rolled too, and
-- never gets them. Each name must stay a site's name: a renamed site would be rolled again there.
SolarSites.ROLLED_AT_ONCE = {
    "Pasture north of Rosewood", "Pasture south-east of Rosewood", "Pasture west of Muldraugh",
    "Pasture north-west of Muldraugh", "Pasture west of West Point", "Pasture by Valley Station",
    "Pasture by Brandenburg", "Farm south of Riverside", "Farm east of Rosewood", "Barn west of West Point",
    "Scenic Grove Trailer Park", "Dixie Trailer Park", "Bright Valley Trailer Park", "Camp Fitzgerald cabin",
    "Relay shed north of Brandenburg", "Relay shed by Irvington", "Relay hut west of Irvington",
    "Relay station west of Riverside", "Deer Valley Power yard", "Deerhead Lake ranger station",
    "Doe Valley ranger station", "Road works north of Muldraugh", "Road works east of Riverside",
    "Road works in Rosewood", "Checkpoint on the highway south of Louisville",
    "Checkpoint on the road south-east of Louisville", "Checkpoint on the road east of Louisville",
}

-- A mount of SolarSiteLocations to its kind (a Sprites and Specs.mounts key) and its material.
local MOUNTS = {
    flat = { kind = "flat" },
    wallMetal = { kind = "wall", material = "metal" },
    rackMetal = { kind = "rack", material = "metal" },
    rackWood = { kind = "rack", material = "wood" },
}

---@type SGlobalObjectSystem?
local system

--- The sites of every map the world is made of.
function SolarSites.sites()
    local sites = {}
    for map in string.gmatch(getWorld():getMap(), "[^;]+") do
        for _, site in ipairs(LOCATIONS[map] or {}) do
            table.insert(sites, site)
        end
    end
    return sites
end

--- The kind of a SolarSiteLocations mount: a Sprites and Specs.mounts key.
function SolarSites.mountKind(mount)
    return MOUNTS[mount].kind
end

--- The tile of a SolarSiteLocations mount facing `facing`.
function SolarSites.mountSprite(mount, facing)
    local spec = MOUNTS[mount]
    local sprite = Sprites[spec.kind]
    return spec.material and sprite[spec.material][facing] or sprite
end

local function moduleCount(kind, mount)
    local range = SolarSites.KINDS[kind].modules
    if range then
        return Chance.between(range.min, range.max)
    end
    return Specs.mounts[SolarSites.mountKind(mount)].modules
end

-- Placing

-- The square at the far end of a spot's line (`toX`, `toY`, `toZ`), or nil while it isn't loaded.
local function farEnd(spot)
    return getSquare(spot.toX, spot.toY, spot.toZ)
end

--- A Base.Generator on `square`, plugged in and off, at `condition` with `fuel` litres in its
--- tank: a homestead's, run down and nearly dry (GENERATOR).
function SolarSites.placeGenerator(square, condition, fuel)
    -- On a server the new generator goes to the clients at once, and each setter after that syncs.
    local generator = IsoGenerator.new(instanceItem("Base.Generator"), square:getCell(), square)
    generator:setConnected(true)
    generator:setCondition(condition)
    generator:setFuel(fuel)
    return generator
end

-- A free floor square in a room, where a bank or a crate stands; nil if the square is one, else why
-- not.
local function notFreeIndoors(square)
    if not (PowerBank.canPlaceBank(square) and square:isFree(false)) then
        return "no free floor indoors"
    end
end

-- A square of a building, whose house the garden lights and pamphlet spots fill; nil if the square
-- is one, else why not.
local function notInBuilding(square)
    if not square:getBuilding() then
        return "no building"
    end
end

-- What a spot (its global object's modData) puts down on its square, by its `what`. A spot that
-- `waits` is placed at a later minute once `ready(square, spot)`, if given, says all it needs is
-- loaded: vehicles can't safely join the world while their chunk is still loading. A `line` puts
-- things down at both its ends, the far one (`toX`, `toY`, `toZ`) maybe in another chunk, once both
-- are loaded (placeLines). `refuses(square, spot)`, if given, says why what stands on its squares
-- now keeps it out, or nil; on open ground that is RuralFinds' rule, indoors a free floor, at a
-- house a building. A mount on a roof or a wall goes where the map gives it. Its `place` returns
-- whether the game took it. A refused spot is kept and retried when its chunk next loads.
local SPOTS = {
    panel = {
        refuses = function(square, spot)
            if SolarSites.mountKind(spot.mount) == "rack" and not RuralFinds.canStand(square) then
                return "no open ground for a rack"
            end
        end,
        place = function(square, spot)
            local modules = Finds.siteModules(moduleCount(spot.siteKind, spot.mount))
            Place.panel(square, SolarSites.mountSprite(spot.mount, spot.facing), modules)
            return true
        end,
    },
    bank = {
        refuses = notFreeIndoors,
        place = function(square, spot)
            WorldSpawns.placeBank(square, spot.stock)
            return true
        end,
    },
    -- A crate a world armed at the power yard before the yard lost it (WorldSpawns.CRATE_STOCK).
    crate = {
        refuses = notFreeIndoors,
        place = function(square, spot)
            WorldSpawns.placeCrate(square, spot.stock)
            return true
        end,
    },
    -- The promise is saved with the house's garden light rolls, so it outlives a quit before the
    -- house's surroundings load, and the house's one roll keeps it.
    gardenLights = {
        refuses = notInBuilding,
        place = function(square)
            GardenLights.promise(square:getBuilding():getDef())
            return true
        end,
    },
    arrowBoard = {
        waits = true,
        place = function(square, spot) return ArrowBoard.spawn(square, spot.facing) ~= nil end,
    },
    -- The wind charger on its square and the bank it is wired to at the far end. It was wired in
    -- while its controller worked, so it is wired whether or not the bank has a slot for it now:
    -- it makes nothing until the bank has (Bank:updateSources).
    windCharger = {
        line = true,
        refuses = function(square, spot)
            return RuralFinds.refusal("wind", square) or notFreeIndoors(farEnd(spot))
        end,
        place = function(square, spot)
            local charger = RuralFinds.placeAt("wind", square)
            local bank = WorldSpawns.placeBank(farEnd(spot), spot.stock)
            local why = Sources.connectRefusal(charger, Squares.positionOf(bank))
            if why then
                print("RenewableEnergy: the wind charger at " .. square:getX() .. "," .. square:getY() .. " stays unwired: " .. why)
            else
                SourceSite.connectSource(charger, bank)
            end
            return true
        end,
    },
    -- The gas source (`source`, a RuralFinds find) on its square and its generator at the far end.
    gasLine = {
        line = true,
        refuses = function(square, spot)
            local why = RuralFinds.refusal(spot.source, square)
            if why then
                return why
            end
            if not RuralFinds.canStand(farEnd(spot)) then
                return "no open ground for the generator"
            end
        end,
        place = function(square, spot)
            local source = RuralFinds.placeAt(spot.source, square)
            local spec = SolarSites.GENERATOR
            local generator = SolarSites.placeGenerator(farEnd(spot), Chance.between(spec.condition.min, spec.condition.max),
                Chance.within(spec.fuel.min, spec.fuel.max))
            GasLines.fit(generator, source)
            return true
        end,
    },
    -- Waits for the whole house to load, so that every container is there to choose from.
    pamphlet = {
        waits = true,
        ready = function(square)
            local building = square:getBuilding()
            return building == nil or building:getDef():isFullyStreamedIn()
        end,
        refuses = notInBuilding,
        place = function(square)
            RuralFinds.leaveReading(square:getBuilding():getDef(), RuralFinds.PAMPHLET)
            return true
        end,
    },
}

-- Places the spot on its square and forgets it, unless what stands there now refuses it or the
-- game doesn't take it; a refused spot says why in the log.
local function placeSpot(object, square, spot)
    local kind = SPOTS[spot.what]
    local why = kind.refuses and kind.refuses(square, spot)
    if why then
        print("RenewableEnergy: the " .. spot.what .. " spot at " .. square:getX() .. "," .. square:getY() .. ","
            .. square:getZ() .. " waits: " .. why)
    elseif kind.place(square, spot) then
        system:removeObject(object)
    end
end

-- Rolling

--- The spots `site` may keep, each { x, y, z, fields, claims }: `fields` its global object's
--- modData, `claims` the finds { kind, x, y } it stands for (RuralFinds.claim), if any. Answers the
--- panel spots, of which the site keeps some (addSite), and then the others, in the order it keeps
--- them.
function SolarSites.spotsOf(site)
    local kind = SolarSites.KINDS[site.kind]
    local panels, spots = {}, {}
    local function add(list, at, z, fields, claims)
        table.insert(list, { x = at[1], y = at[2], z = z, fields = fields, claims = claims })
    end
    for _, panel in ipairs(kind.panels and site.panels or {}) do
        add(panels, panel, panel[3], { what = "panel", siteKind = site.kind, mount = panel[4], facing = panel[5] })
    end
    if kind.bank then
        add(spots, site.bank, site.bank[3], { what = "bank", stock = kind.bank })
    end
    if kind.gardenLights then
        add(spots, site.house, 0, { what = "gardenLights" })
    end
    if kind.arrowBoard then
        local at = site.arrowBoard
        add(spots, at, at[3], { what = "arrowBoard", facing = at[4] })
    end
    if kind.wind then
        local at, bank = site.windCharger, site.bank
        add(spots, at, at[3], { what = "windCharger", stock = kind.wind, toX = bank[1], toY = bank[2], toZ = bank[3] },
            { { "wind", at[1], at[2] }, { "wind", bank[1], bank[2] } })
    end
    if kind.gas then
        local at, generator = site[kind.gas], site.generator
        add(spots, at, at[3], { what = "gasLine", source = kind.gas, toX = generator[1], toY = generator[2], toZ = generator[3] },
            { { kind.gas, at[1], at[2] } })
    end
    if kind.pamphlet then
        add(spots, site.house, 0, { what = "pamphlet" })
    end
    return panels, spots
end

-- Keeps the spot as a global object, unless one waits on its square already, and counts its finds
-- as the finds of the buildings they stand by from now on, since their own roll can come before
-- the spot is placed.
local function addSpot(spot)
    if not system:getObjectAt(spot.x, spot.y, spot.z) then
        local modData = system:newObject(spot.x, spot.y, spot.z):getModData()
        for key, value in pairs(spot.fields) do
            modData[key] = value
        end
    end
    for _, claim in ipairs(spot.claims or {}) do
        RuralFinds.claim(claim[1], claim[2], claim[3])
    end
end

--- Keeps the spots a site uses (spotsOf), to be placed when their chunks load: as many of its panel
--- spots as its kind rolls, and every other.
function SolarSites.addSite(site)
    local panels, spots = SolarSites.spotsOf(site)
    local range = SolarSites.KINDS[site.kind].panels
    if range then
        for _, spot in ipairs(Chance.pickSome(panels, Chance.between(range.min, range.max))) do
            addSpot(spot)
        end
    end
    for _, spot in ipairs(spots) do
        addSpot(spot)
    end
end

-- By site name, the sites the world has rolled: the system's `rolled`.
local function rolledSites()
    local modData = system:getModData()
    if type(modData.rolled) ~= "table" then
        local rolled = {}
        if modData.rolled == true then
            for _, name in ipairs(SolarSites.ROLLED_AT_ONCE) do
                rolled[name] = true
            end
        end
        modData.rolled = rolled
    end
    return modData.rolled
end

--- The chance the world places the site when it rolls it: the Solar Sites option, or certain for
--- an `always` site; the option at 0 leaves out `always` sites too.
function SolarSites.siteChance(site)
    local chance = SandboxVars.RenewableEnergy.SolarSites / 100
    return (chance > 0 and site.always) and 1 or chance
end

--- Rolls each of `sites` (the world's, if not given) that the world hasn't rolled yet, at its
--- SolarSites.siteChance, and keeps it rolled whether or not it came up.
function SolarSites.rollNew(sites)
    local rolled = rolledSites()
    for _, site in ipairs(sites or SolarSites.sites()) do
        if not rolled[site.name] then
            rolled[site.name] = true
            if Chance.hit(SolarSites.siteChance(site)) then
                SolarSites.addSite(site)
            end
        end
    end
end

-- Puts a spot that waits in BuildingWatch's queue: placed once it is ready, dropped if its square
-- unloads first, to come back when its chunk loads again.
local function waitToPlace(x, y, z, spot)
    local kind = SPOTS[spot.what]
    BuildingWatch.waitFor("SolarSites|" .. x .. "," .. y .. "," .. z, x, y, z, function(square)
        return system:getObjectAt(x, y, z) == nil or not kind.ready or kind.ready(square, spot)
    end, function(square)
        local object = system:getObjectAt(x, y, z)
        if object then
            placeSpot(object, square, spot)
        end
    end)
end

-- The lines whose chunk has loaded, each { x, y, z, spot } by place (Squares.placeKey), and whether
-- any chunk has loaded since they were last tried.
local lines, chunkLoaded = {}, false

-- Places each line whose far end is loaded, on the tick after a chunk loads, and drops one whose
-- square has unloaded, to come back when its chunk loads again. On a server that tick falls in the
-- frame that loaded the chunk, before the server sends it to a client that asked for it
-- (GameServer.main: ServerMap.preupdate loads, OnTick, then PlayerDownloadServer.update copies the
-- chunk), so the client's copy holds the line. Placed in a later frame, a line's objects reach a
-- client still loading that chunk as an AddItemToMap it drops (AddItemToMapPacket.processClient),
-- and the copy it gets is older than them.
local function placeLines()
    if not chunkLoaded then
        return
    end
    chunkLoaded = false
    local tried = lines
    lines = {}
    for key, line in pairs(tried) do
        local object = system:getObjectAt(line.x, line.y, line.z)
        local square = getSquare(line.x, line.y, line.z)
        if object and square then
            if farEnd(line.spot) then
                placeSpot(object, square, line.spot)
            else
                lines[key] = line
            end
        end
    end
end

-- Places and forgets every spot in the chunk that needn't wait; a line waits for the next tick.
local function placeChunk(wx, wy)
    local objects = system:getObjectsInChunk(wx, wy)
    for i = objects:size() - 1, 0, -1 do
        local object = objects:get(i)
        local x, y, z = object:getX(), object:getY(), object:getZ()
        -- A copy: removeObject wipes the object's modData (GlobalObject.Reset).
        local spot = copyTable(object:getModData())
        local square = getSquare(x, y, z)
        local kind = SPOTS[spot.what]
        if kind.line then
            lines[Squares.placeKey(x, y, z)] = { x = x, y = y, z = z, spot = spot }
        elseif kind.waits then
            waitToPlace(x, y, z, spot)
        elseif square then
            placeSpot(object, square, spot)
        end
    end
    system:finishedWithList(objects)
end

-- Called by SGlobalObjectSystem.chunkLoaded with the system's modData as self.
local function onChunkLoaded(_self, wx, wy)
    placeChunk(wx, wy)
end

-- SGlobalObjectSystem throws for a system without this; the spots concern only the server.
local function getInitialStateForClient()
    return nil
end

local function onSGlobalObjectSystemInit()
    system = SGlobalObjects.registerSystem(SolarSites.SYSTEM_NAME)
    system:setModDataKeys({ "rolled" })
    system:setObjectModDataKeys({ "what", "siteKind", "mount", "facing", "stock", "source", "toX", "toY", "toZ" })
    local modData = system:getModData()
    modData.OnChunkLoaded = onChunkLoaded
    modData.getInitialStateForClient = getInitialStateForClient
    SolarSites.rollNew()
end

Events.OnSGlobalObjectSystemInit.Add(onSGlobalObjectSystemInit)
-- Any chunk's: a line's far end may lie in a chunk without spots.
Events.LoadChunk.Add(function() chunkLoaded = true end)
Events.OnTick.Add(placeLines)

return SolarSites
