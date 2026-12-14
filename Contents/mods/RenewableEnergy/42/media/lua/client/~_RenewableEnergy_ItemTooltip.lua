-- Adds a strip of figures under the tooltip of the mod's hardware, read from the modules that own
-- them: a battery's capacity, stored energy, cycle life and repair limits; a module's output now
-- against its rating and its seal limit, and a mount's for each module it holds; a bank's parts and
-- inputs; an inverter's ratings; blades' break wind; a gas bag's size and life. The tooltip's
-- sentence (its script's Tooltip) is drawn by Java with getText and no arguments, so it states no
-- figures (dev/check/tooltips.py) and they all live here. Java draws the tooltip, so the rows are
-- a strip drawn after ISToolTipInv.render. Named to load after every other mod's client Lua, so it
-- wraps their render rather than being replaced.

require "ISUI/ISToolTipInv"
local Specs = require "RenewableEnergy/Specs"
local Recipes = require "RenewableEnergy/Recipes"
local Wind = require "RenewableEnergy/Wind"
local Battery = require "RenewableEnergy/PowerBank/Battery"
local ModuleRepair = require "RenewableEnergy/PowerBank/ModuleRepair"
local Panel = require "RenewableEnergy/PowerBank/Panel"
local Digester = require "RenewableEnergy/Biogas/Digester"
local GasKit = require "RenewableEnergy/GasLine/GasKit"
local SolarCellCharger = require "RenewableEnergy/Gadgets/SolarCellCharger"
local Format = require "RenewableEnergy/UI/Format"

local PAD = 5

local function row(labelKey, value)
    return { getText(labelKey) .. ":", value }
end

local function count(n)
    return string.format("%d", n)
end

-- "150 of 160 W": what modules make in full sun now, of what they make new (Panel.moduleWatts).
local function outputOf(now, rated)
    return getText("IGUI_RenewableEnergy_OutputOf", string.format("%d", round(now)), Format.watts(rated))
end

-- A limit in condition points, as a share of the type's ConditionMax: "75%".
local function limit(fullType, condition)
    return Format.condition(fullType, math.max(0, condition))
end

-- The strip's rows by item type: function(item) returning { label, value } rows.
local ROWS = {}

for fullType, spec in pairs(Specs.batteries) do
    ROWS[fullType] = function(item)
        local wh, repaired = Battery.nominalWh(item), item:getHaveBeenRepaired()
        return {
            row("IGUI_RenewableEnergy_Capacity", Format.wattHours(wh)),
            row("IGUI_RenewableEnergy_Stored", Format.wattHours(wh * item:getCurrentUsesFloat())),
            row("IGUI_RenewableEnergy_ChargeCycles", count(spec.cyclesAt50)),
            row("IGUI_RenewableEnergy_ServiceLimit", limit(fullType, Battery.serviceLimit(repaired))),
            row("IGUI_RenewableEnergy_RepairLimit", limit(fullType, Battery.repairLimit(repaired))),
        }
    end
end

for fullType, spec in pairs(Specs.modules) do
    ROWS[fullType] = function(item)
        return {
            row("IGUI_RenewableEnergy_Output", outputOf(Panel.moduleWatts(fullType, item:getCondition()), spec.watts)),
            row("IGUI_RenewableEnergy_SealLimit", limit(fullType, ModuleRepair.sealCap(fullType, item:getHaveBeenRepaired()))),
        }
    end
end

-- A mount's modules change only by making a new item.
for fullType, mount in pairs(Recipes.MOUNTS) do
    ROWS[fullType] = function(item)
        local rows, now, rated = {}, 0, 0
        for _, held in ipairs(Panel.modulesOf(item, mount.kind)) do
            local watts, best = Panel.moduleWatts(held.type, held.condition), Specs.modules[held.type].watts
            table.insert(rows, { getItemNameFromFullType(held.type) .. ":", outputOf(watts, best) })
            now, rated = now + watts, rated + best
        end
        table.insert(rows, row("IGUI_RenewableEnergy_Output", outputOf(now, rated)))
        table.insert(rows, row("IGUI_RenewableEnergy_BankInputs", count(Specs.mounts[mount.kind].slots)))
        return rows
    end
end

for fullType, spec in pairs(Specs.banks) do
    local inputs = count(Specs.freeSlots)
    if spec.maxControllers > 0 then
        inputs = getText("IGUI_RenewableEnergy_InputsUpTo", inputs,
            count(Specs.freeSlots + spec.maxControllers * Specs.slotsPerController))
    end
    ROWS[fullType] = function()
        return {
            row("IGUI_RenewableEnergy_SlotBatteries", count(spec.maxBatteries)),
            row("IGUI_RenewableEnergy_SlotInverters", count(spec.maxInverters)),
            row("IGUI_RenewableEnergy_SlotChargers", count(spec.maxChargers)),
            row("IGUI_RenewableEnergy_SlotControllers", count(spec.maxControllers)),
            row("IGUI_RenewableEnergy_BankInputs", inputs),
        }
    end
end

for fullType, spec in pairs(Specs.inverters) do
    ROWS[fullType] = function()
        local rows = {
            row("IGUI_RenewableEnergy_Carries", Format.watts(spec.watts)),
            row("IGUI_RenewableEnergy_IdleDraw", Format.watts(spec.idle)),
            row("IGUI_RenewableEnergy_Efficiency", Format.percent(spec.efficiency)),
        }
        if spec.chargerWatts > 0 then
            table.insert(rows, row("IGUI_RenewableEnergy_BuiltInCharger", Format.watts(spec.chargerWatts)))
        end
        return rows
    end
end

ROWS[Specs.controller] = function()
    return { row("IGUI_RenewableEnergy_AddsInputs", count(Specs.slotsPerController)) }
end

-- Blades turned aside on a furling turbine break only furledBladeKph above their own break wind.
local furledBladeKph = Wind.SPEC.turbines.alternator.furledBladeKph
local function kph(value)
    return getText("IGUI_RenewableEnergy_KilometresPerHour", count(value))
end
for _, blades in pairs(Wind.SPEC.blades) do
    ROWS[blades.item] = function()
        return {
            row("IGUI_RenewableEnergy_BreaksAbove", kph(blades.breakKph)),
            row("IGUI_RenewableEnergy_BreaksAboveOnTurbine", kph(blades.breakKph + furledBladeKph)),
        }
    end
end

-- A tarp gas bag lasts on a digester until its wear (Digester.HOLDERS, condition points of 100 a
-- day) takes what condition it has left.
local tarp = Digester.HOLDERS.tarp
ROWS[tarp.item] = function(item)
    local days = 100 * item:getCondition() / item:getConditionMax() / tarp.wearPerDay
    return {
        row("IGUI_RenewableEnergy_GasHeld", Format.cubicMetres(tarp.capacity)),
        row("IGUI_RenewableEnergy_LastsOnDigester", Format.duration(days * 24)),
    }
end

ROWS[GasKit.ITEM] = function()
    return { row("IGUI_RenewableEnergy_Carries", Format.watts(GasKit.CAP_W)) }
end

ROWS[SolarCellCharger.ITEM] = function()
    return { row("IGUI_RenewableEnergy_SlotBatteries", count(SolarCellCharger.SLOTS)) }
end

-- The strip's rows of `item` as { label, value }, or nil for an item without one.
local function linesOf(item)
    local rows = ROWS[item:getFullType()]
    return rows and rows(item)
end

-- The strip of the item last drawn, rebuilt only when the item, its charge, its condition or the
-- font changes, since render runs every frame.
local strip = {}

local function stripFor(item, font)
    local uses, condition = item:getCurrentUsesFloat(), item:getCondition()
    if strip.item == item and strip.uses == uses and strip.condition == condition and strip.font == font then
        return strip
    end
    local lines = linesOf(item)
    local textManager = getTextManager()
    local labelWidth, valueWidth = 0, 0
    for _, line in ipairs(lines or {}) do
        labelWidth = math.max(labelWidth, textManager:MeasureStringX(font, line[1]))
        valueWidth = math.max(valueWidth, textManager:MeasureStringX(font, line[2]))
    end
    strip = { item = item, uses = uses, condition = condition, font = font, lines = lines, labelWidth = labelWidth,
        valueWidth = valueWidth, lineHeight = textManager:getFontHeight(font) }
    return strip
end

local vanillaRender = ISToolTipInv.render

function ISToolTipInv:render()
    vanillaRender(self)
    -- Vanilla skips the tooltip while a context menu is open. It also shows fluid containers
    -- (ISFluidBar) and resources (ISEnergyBar), which lack the item methods the strip reads.
    if not instanceof(self.item, "InventoryItem") or (ISContextMenu.instance and ISContextMenu.instance.visibleCheck) then
        return
    end

    local rows = stripFor(self.item, self.tooltip:getFont())
    if not rows.lines then
        return
    end
    local font, lineHeight = rows.font, rows.lineHeight
    local width = math.max(self.width, PAD + rows.labelWidth + PAD + rows.valueWidth + PAD)
    local height = PAD + lineHeight * #rows.lines + PAD
    local top = self.height
    -- Flip above the tooltip if the strip would leave the screen.
    if self:getAbsoluteY() + top + height > getCore():getScreenHeight() then
        top = -height
    end
    local background, border = self.backgroundColor, self.borderColor
    self:drawRect(0, top, width, height, background.a, background.r, background.g, background.b)
    self:drawRectBorder(0, top, width, height, border.a, border.r, border.g, border.b)
    local y = top + PAD
    for _, line in ipairs(rows.lines) do
        self:drawText(line[1], PAD, y, 1.0, 1.0, 0.8, 1.0, font)
        self:drawText(line[2], PAD + rows.labelWidth + PAD, y, 1.0, 1.0, 1.0, 1.0, font)
        y = y + lineHeight
    end
end
