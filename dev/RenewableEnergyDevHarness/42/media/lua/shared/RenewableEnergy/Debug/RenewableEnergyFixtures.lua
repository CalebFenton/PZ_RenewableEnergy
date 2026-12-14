-- Development only, not published. States of the mod's things, and what its jobs ask of a
-- character, that both the tests and the promo shots set, so that each is written in one place.

local Battery = require "RenewableEnergy/PowerBank/Battery"
local Digester = require "RenewableEnergy/Biogas/Digester"

local Fixtures = {}

-- Vanilla walls the tests and the shots put up, by the edge of its square each stands on: brick,
-- and the wooden wall a player builds.
Fixtures.BRICK_WALL = { north = "walls_exterior_house_01_1", west = "walls_exterior_house_01_0" }
Fixtures.WOODEN_WALL = { north = "walls_exterior_wooden_01_25", west = "walls_exterior_wooden_01_24" }

--- Saved fields of a started, mature digester of tier `tier`, past its startup and settled down,
--- holding its tier's potential cap, with `fields`' fields over them.
function Fixtures.matureDigester(tier, fields)
    local state = { fed = true, started = true, gasHours = 1000, potential = Digester.TIERS[tier].potentialCap,
        temp = 30, acid = 0, sour = false, sludge = 0 }
    for key, value in pairs(fields or {}) do
        state[key] = value
    end
    return state
end

--- A working bank of tile `sprite` on `square` (BankSystem.place), its container holding `items`
--- (full types) put straight in, as world spawns stock a bank, each battery at `charge`. Authority
--- only.
function Fixtures.placeBank(square, sprite, items, charge)
    -- A server module, which loads after this file.
    local BankSystem = require "RenewableEnergy/PowerBank/BankSystem"
    return BankSystem.place(square, sprite, nil, function(container)
        for _, fullType in ipairs(items) do
            local item = container:AddItem(fullType)
            if item and Battery.isBattery(item) then
                Battery.setCharge(item, charge)
            end
        end
    end)
end

--- What the materials list `list` (cf_commonlib's Materials) asks a character for: `perks`, each
--- { perk, level }, and `items`, each { type, count }. An item counted in uses comes as one whole
--- item, which holds more uses than any job takes. Water is the caller's own to pour.
function Fixtures.materialsToGive(list)
    local perks, items = {}, {}
    for _, material in ipairs(list) do
        if material.perk then
            table.insert(perks, { perk = Perks[material.perk], level = material.need })
        elseif material.item then
            table.insert(items, { type = material.item, count = material.uses and 1 or material.need or 1 })
        end
    end
    return perks, items
end

return Fixtures
