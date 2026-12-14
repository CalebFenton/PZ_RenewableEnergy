-- Both sides register a Global Object System under SYSTEM_NAME, which keeps each bank's state
-- while its chunk is unloaded and copies its small `summary` to every client; the whole `status`
-- goes only to players watching it.

local Utilities = require "RenewableEnergy/Utilities"
local Specs = require "RenewableEnergy/Specs"
local Sprites = require "RenewableEnergy/Sprites"
local GeneratorReach = require "cf_commonlib/GeneratorReach"
local GlobalObjects = require "cf_commonlib/GlobalObjects"
local Squares = require "cf_commonlib/Squares"

local PowerBank = {}
-- A bank's containers name acceptItem by Lua path.
RenewableEnergy = RenewableEnergy or {}
RenewableEnergy.PowerBank = PowerBank

PowerBank.SYSTEM_NAME = "renewable_energy_powerbank"
-- The sendServerCommand module and command that carry a bank's status to the players watching it.
PowerBank.COMMAND_MODULE, PowerBank.STATUS_COMMAND = "RenewableEnergyBankStatus", "status"
-- The commands a client sends the bank system with a bank's place: watch and unwatch its status
-- (BankSystem.watchStatus), resync its object, and air, which the server answers in COMMAND_MODULE
-- with whether the map building it stands in is toxic (BankFumes.lua).
PowerBank.WATCH_COMMAND, PowerBank.UNWATCH_COMMAND = "watch", "unwatch"
PowerBank.RESYNC_COMMAND, PowerBank.AIR_COMMAND = "resync", "air"
-- Longer gaps than this between a bank's passes, or the storm clock's (PanelStorms), in hours (a
-- save loaded after the clock jumped) count as this long, so no pass counts days of weather at once.
PowerBank.LONGEST_PASS = 24

-- Placed bank sprite, in any facing or fixed (Sprites.fixedTiles), to its Specs.banks row and the
-- item it is.
local BANKS_BY_SPRITE = {}
for fullType, bank in pairs(Specs.banks) do
    for _, name in pairs(Sprites[bank.sprite]) do
        BANKS_BY_SPRITE[name] = { fullType = fullType, spec = bank }
    end
end
for fixed, twin in pairs(Sprites.fixedTiles) do
    BANKS_BY_SPRITE[fixed] = BANKS_BY_SPRITE[twin]
end

-- Every placed bank tile's sprite name: PowerBank.feature.sprites once declared below.
local bankSprites = {}
for name in pairs(BANKS_BY_SPRITE) do
    table.insert(bankSprites, name)
end

--- The bank a placed sprite is: { fullType, spec }, or nil.
function PowerBank.bankOfSprite(name)
    return name and BANKS_BY_SPRITE[name]
end

--- Whether an object is a working bank: a bank tile turned into the generator that powers
--- the squares around it.
function PowerBank.isBank(isoObject)
    return instanceof(isoObject, "IsoGenerator") and PowerBank.bankOfSprite(Sprites.nameOf(isoObject)) ~= nil
end

-- A bank is a generator to the game, but none of vanilla's.
GeneratorReach.excludeGenerators(PowerBank.isBank)

--- The working bank on a square, or nil.
function PowerBank.findOn(square)
    return Squares.findObjectOn(square, PowerBank.isBank)
end

--- Where a bank may be placed: in a room, as the game decides (IsoGridSquare.isInARoom), which
--- counts a room a player built walled all round and roofed all over, on a dedicated server too.
--- Returns true, or false and the translation key of the reason.
function PowerBank.canPlaceBank(square)
    if square and square:isInARoom() then
        return true
    end
    return false, "Tooltip_RenewableEnergy_BankIndoorsOnly"
end

--- Every kind of bank part: its item types (each type's Specs row), the bank record field that
--- lists the bank's parts of the kind (Bank.SAVED_FIELDS), the Specs.banks field that caps how
--- many a bank takes, and whether Electronics Scrap repairs it.
PowerBank.PARTS = {
    battery = { types = Specs.batteries, field = "batteries", max = "maxBatteries" },
    inverter = { types = Specs.inverters, field = "inverters", max = "maxInverters", repairable = true },
    charger = { types = { [Specs.charger] = {} }, field = "chargers", max = "maxChargers" },
    controller = { types = { [Specs.controller] = {} }, field = "controllers", max = "maxControllers", repairable = true },
}

local PART_KINDS = {}
for kind, part in pairs(PowerBank.PARTS) do
    for fullType in pairs(part.types) do
        PART_KINDS[fullType] = kind
    end
end

--- What kind of bank part an item type is (a PowerBank.PARTS key), or nil.
function PowerBank.partKind(fullType)
    return fullType and PART_KINDS[fullType]
end

--- Whether an item type is a bank part that Electronics Scrap repairs.
function PowerBank.isRepairable(fullType)
    local kind = PowerBank.partKind(fullType)
    return kind ~= nil and PowerBank.PARTS[kind].repairable == true
end

--- The bank container's filter (ItemContainer.isItemAllowed). Parts go in only by being wired
--- in, which moves them without asking the filter, so it refuses every transfer.
function PowerBank.acceptItem(container, item)
    return false
end

-- A running generator plugged in within this many squares of a bank on either axis, on the bank's
-- floor, carries the bank's load in its place (Bank:backupCarriesLoad). A failsafe's generator
-- need only reach the bank.
PowerBank.BACKUP_REACH = 3

--- The failsafe's thresholds, in percent of a bank's charge: below `start` it starts its generator,
--- at `stop` it stops it (the FailsafeStartCharge and FailsafeStopCharge options).
function PowerBank.failsafeRange()
    local options = SandboxVars.RenewableEnergy
    return options.FailsafeStartCharge, options.FailsafeStopCharge
end

-- What keeps a bank from carrying its load, in the order the status window names it: each a
-- Bank:state key, the test that fails it, and the translation key a job switching it on says.
local READINESS = {
    { state = "outdoors", fails = function(s) return s.indoors == false end },
    { state = "noInverter", fails = function(s) return (s.limitW or 0) <= 0 end,
        refusal = "Tooltip_RenewableEnergy_NoInverter" },
    { state = "noBatteries", fails = function(s) return (s.capacityWh or 0) <= 0 end,
        refusal = "Tooltip_RenewableEnergy_NoBatteries" },
    { state = "disconnected", fails = function(s) return s.connected == false end },
    { state = "off", fails = function(s) return not s.on end },
    { state = "grid", fails = function(s) return s.grid == true end },
}

--- What first keeps a bank in `snapshot` from carrying its load ({ indoors, limitW, capacityWh,
--- connected, on, grid }; an indoors or connected the caller doesn't know is nil, which passes):
--- the Bank:state key and, where a job is told it, its translation key; nil when it can.
function PowerBank.blocker(snapshot)
    for _, rule in ipairs(READINESS) do
        if rule.fails(snapshot) then
            return rule.state, rule.refusal
        end
    end
    return nil
end

--- The whole status of the bank `isoObject` (see Bank:buildStatus), or nil. It reaches only the
--- players watching it, and the authority keeps it only while someone does.
function PowerBank.statusOf(isoObject)
    local bank = PowerBank.objectAt(isoObject:getX(), isoObject:getY(), isoObject:getZ())
    return bank and bank.status
end

--- The bank the source on this square is connected to, as { x, y, z }, or nil. The authority
--- reads the bank's own list of sources; a client has only the summary the server last sent.
function PowerBank.bankOfSource(x, y, z)
    local found
    local authority = PowerBank.serverSystem ~= nil
    PowerBank.each(function(bank)
        local sources = authority and bank.sources or (bank.summary and bank.summary.sources)
        for _, source in ipairs(sources or {}) do
            if source.x == x and source.y == y and source.z == z then
                found = { x = bank.x, y = bank.y, z = bank.z }
                return true
            end
        end
    end)
    return found
end

--- The bank the placed source `isoObject` is connected to, as { x, y, z }, or nil.
function PowerBank.connectedBank(isoObject)
    return PowerBank.bankOfSource(isoObject:getX(), isoObject:getY(), isoObject:getZ())
end

--- Whether a source at x, y, z is within reach of `bank`, anything with x, y and z: as far as a
--- generator powers (GeneratorReach.covers).
function PowerBank.inSourceReach(bank, x, y, z)
    return GeneratorReach.covers(bank.x, bank.y, bank.z, x, y, z)
end

--- Why `bank` can't take a source that takes `slots` input slots now, or nil, in this order: "no
--- bank"; `placeRefusal(bankPosition)`, why the source can't feed that bank from where it stands;
--- the bank not connected itself (its own Connect Bank, as a generator's); too few input slots
--- free in this side's summary, which the authority recounts from the bank's container first.
--- Sources already on a bank stay when it is disconnected.
function PowerBank.sourceRefusal(bank, slots, placeRefusal)
    local summary = PowerBank.isBank(bank) and PowerBank.currentSummary(bank)
    if not summary then
        return "no bank"
    end
    local placed = placeRefusal(Squares.positionOf(bank))
    if placed then
        return placed
    elseif not bank:isConnected() then
        return "Tooltip_RenewableEnergy_BankNotConnected"
    elseif slots > summary.freeSlots then
        return "Tooltip_RenewableEnergy_NoInputSlot"
    end
    return nil
end

GlobalObjects.declare(PowerBank, {
    prefix = Utilities.CLASS_PREFIX, name = "Bank", isObject = PowerBank.isBank,
    sprites = bankSprites, accept = "RenewableEnergy.PowerBank.acceptItem",
})

return PowerBank
