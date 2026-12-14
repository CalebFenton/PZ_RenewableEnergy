require "RenewableEnergy/Debug/RenewableEnergyTestLib"
local Kinds = require "RenewableEnergy/Debug/RenewableEnergyTestKinds"
local Battery = require "RenewableEnergy/PowerBank/Battery"

-- Fixtures of the world and loot tests.

local T = RenewableEnergyTest

--- Expects every charge of `charges` to be one a found battery holds (Battery.FOUND_CHARGE).
function T.expectFoundCharges(charges, what)
    local range = Battery.FOUND_CHARGE
    for _, charge in ipairs(charges) do
        T.expect(Kinds.inRange(charge, range), what .. " holds a battery at " .. charge .. ", expected " .. range.min .. " to "
            .. range.max)
    end
end

return T
