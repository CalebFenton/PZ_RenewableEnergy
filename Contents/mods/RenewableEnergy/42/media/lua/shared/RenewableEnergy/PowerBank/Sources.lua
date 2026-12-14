-- Every kind of source a bank takes, by its Sprites.kindOf kind: its family, which decides how a
-- bank runs it (server/RenewableEnergy/PowerBank/<Family>Source.lua), and its row of its owner's
-- ratings (Specs.mounts, Wind.SPEC.turbines, Treadmill.SPEC). A new kind needs its row, its
-- sprites and its name in the status window (StatusRows' SOURCE_NAMES); a new family, its row of
-- FAMILIES, its server module (Bank.FAMILY) and its output in the status window (StatusRows'
-- OUTPUTS).

local Specs = require "RenewableEnergy/Specs"
local Sprites = require "RenewableEnergy/Sprites"
local Wind = require "RenewableEnergy/Wind"
local PowerBank = require "RenewableEnergy/PowerBank/PowerBank"
local Treadmill = require "RenewableEnergy/PowerBank/Treadmill"
local GeneratorReach = require "cf_commonlib/GeneratorReach"
local Squares = require "cf_commonlib/Squares"

local Sources = {}

-- Each family, in the order the status window lists them: whether its sources must stand outdoors
-- (a treadmill works under a roof); the bank status fields of its watts now and its watt-hours
-- today, saved, where solarWhToday keeps its older name because saves hold it; and the status
-- window's labels for them, `always` shown or only once it made anything today.
Sources.FAMILIES = {
    { name = "panel", outdoors = true, now = "solarW", today = "solarWhToday",
        nowKey = "IGUI_RenewableEnergy_PanelsNow", todayKey = "IGUI_RenewableEnergy_PanelsToday", always = true },
    { name = "wind", outdoors = true, now = "windW", today = "windWhToday",
        nowKey = "IGUI_RenewableEnergy_WindNow", todayKey = "IGUI_RenewableEnergy_WindToday" },
    { name = "treadmill", outdoors = false, now = "runW", today = "runWhToday",
        nowKey = "IGUI_RenewableEnergy_TreadmillsNow", todayKey = "IGUI_RenewableEnergy_TreadmillsToday" },
}
--- The row of FAMILIES by its name.
Sources.FAMILY = {}
for _, family in ipairs(Sources.FAMILIES) do
    Sources.FAMILY[family.name] = family
end

-- Kind -> { family, spec, isPlaced }: isPlaced(isoObject), if any, whether a tile of the kind is
-- a source yet.
local KINDS = {}
for kind, spec in pairs(Specs.mounts) do
    KINDS[kind] = { family = "panel", spec = spec }
end
for kind, spec in pairs(Wind.SPEC.turbines) do
    KINDS[kind] = { family = "wind", spec = spec }
end
-- A treadmill's tile is a source once it is wired to feed a bank.
KINDS.treadmill = { family = "treadmill", spec = Treadmill.SPEC, isPlaced = Treadmill.isWired }

--- "panel", "wind" or "treadmill" for a source kind; nil for anything else.
function Sources.familyOf(kind)
    local entry = kind and KINDS[kind]
    return entry and entry.family
end

--- The input slots a source of `kind` takes in a bank.
function Sources.slotsOf(kind)
    return KINDS[kind].spec.slots
end

--- Whether snow lies on a source of `kind` until someone sweeps it off (Specs.mounts holdsSnow
--- without shedsSnow).
function Sources.sweepable(kind)
    local entry = kind and KINDS[kind]
    return entry ~= nil and entry.spec.holdsSnow == true and not entry.spec.shedsSnow
end

--- The kind of a placed source (Sprites.kindOf), the way it faces and what it is made of; nil for
--- anything else, a treadmill's tile included until it is wired to feed a bank.
function Sources.kindOf(isoObject)
    local kind, facing, material = Sprites.kindOfObject(isoObject)
    local entry = kind and KINDS[kind]
    if not entry or (entry.isPlaced and not entry.isPlaced(isoObject)) then
        return nil
    end
    return kind, facing, material
end

local function isSource(isoObject)
    return Sources.kindOf(isoObject) ~= nil
end

--- The source on a square, or nil.
function Sources.findOn(square)
    return Squares.findObjectOn(square, isSource)
end

--- Whether a source of `kind` may feed a bank from `square`: outdoors, unless its family works
--- indoors.
function Sources.squareOk(square, kind)
    return square ~= nil and (square:isOutside() or not Sources.FAMILY[KINDS[kind].family].outdoors)
end

--- The banks, as { x, y, z }, a source of `kind` at x, y, z may be connected to.
function Sources.banksInReach(x, y, z, kind)
    local found = {}
    if not Sources.squareOk(getSquare(x, y, z), kind) then
        return found
    end
    PowerBank.each(function(bank)
        if PowerBank.inSourceReach(bank, x, y, z) then
            table.insert(found, { x = bank.x, y = bank.y, z = bank.z })
        end
    end)
    return found
end

--- Why the source `isoObject` can't feed the bank at `bankPosition` ({ x, y, z }) from where it
--- stands, or nil: "out of reach" (or a square it can't work from), or "already connected" to that
--- bank.
function Sources.connectRefusal(isoObject, bankPosition)
    local kind = Sources.kindOf(isoObject)
    if not (kind and Sources.squareOk(isoObject:getSquare(), kind)
        and PowerBank.inSourceReach(bankPosition, isoObject:getX(), isoObject:getY(), isoObject:getZ())) then
        return "out of reach"
    elseif Squares.samePosition(PowerBank.connectedBank(isoObject), bankPosition) then
        return "already connected"
    end
    return nil
end

--- The loaded sources the bank at `bankPosition` ({ x, y, z }) could take now
--- (Sources.connectRefusal) and no bank has yet: one wired to another bank moves over only by its
--- own Connect to that bank.
function Sources.sourcesInReach(bankPosition)
    local found = {}
    -- In reach by the walk, and on no bank, so of connectRefusal only the square is left to ask.
    GeneratorReach.eachSquare(bankPosition.x, bankPosition.y, bankPosition.z, function(square)
        local source = Sources.findOn(square)
        if source and Sources.squareOk(square, Sources.kindOf(source)) and not PowerBank.connectedBank(source) then
            table.insert(found, source)
        end
    end)
    return found
end

return Sources
