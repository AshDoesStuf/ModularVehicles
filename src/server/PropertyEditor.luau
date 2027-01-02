--[[
	PropertyEditor
	Changes the settings of a module (which ones: see shared/Properties). No remote or player handling in
	here: BuildService checks who is asking, this checks the value, writes it, and passes it on to whatever
	else holds a copy of it.

	  PropertyEditor.set(vehicle, part, name, value, plane)   one setting, on the part and its mirror twins
	  PropertyEditor.reset(vehicle, part, plane)              every setting back to its Catalog value

	`plane` is nil (no mirroring) or a plane name (see Mirror). Both return true, or false plus a reason
	the player can be shown.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Drivetrain = require(Shared.Drivetrain)
local Links = require(Shared.Links)
local Mirror = require(Shared.Mirror)
local Properties = require(Shared.Properties)

local Hinges = require(script.Parent.Hinges)
local ModuleSetup = require(script.Parent.ModuleSetup)

local PropertyEditor = {}

-- The part's mirror twins that are the same item (a Screw Piston is Kind "piston" like a plain one, but
-- isn't its twin), so a setting is only ever copied onto a part that really has it
local function twinsOf(vehicle: Model, part: BasePart, plane: string?): { BasePart }
	local list = {}
	for _, twin in Mirror.twins(vehicle, part, plane, true) do
		if twin.part:GetAttribute("ItemId") == part:GetAttribute("ItemId") then
			table.insert(list, twin.part)
		end
	end
	-- the two anchors of a rope share its settings
	local partner = Links.partner(vehicle, part)
	if partner and partner:GetAttribute("ItemId") == part:GetAttribute("ItemId") then
		table.insert(list, partner)
	end
	return list
end

local function write(part: BasePart, spec: Properties.Spec, value: any)
	-- an unset seat key or blueprint is no attribute at all, so it takes no room in a blueprint
	local unset = (spec.type == "key" or spec.type == "blueprint") and value == ""
	part:SetAttribute(spec.name, if unset then nil else value)
	if spec.flag then
		-- set by hand: Drivetrain.refresh leaves this wheel's flags alone from now on
		part:SetAttribute("Manual", true)
	end
	-- a joint's limits and friction also live on its constraint (does nothing for any other part)
	Hinges.refresh(part)
	ModuleSetup.applyMass(part) -- Weightless
end

function PropertyEditor.set(vehicle: Model, part: BasePart, name: any, value: any, plane: string?): (boolean, string?)
	local spec = if typeof(name) == "string" then Properties.find(part, name) else nil
	if not spec then
		return false, "That part has no such setting"
	end
	local clean = Properties.sanitize(spec, value)
	if clean == nil then
		return false, "That isn't a valid value"
	end

	write(part, spec, clean)
	for _, twin in twinsOf(vehicle, part, plane) do
		write(twin, spec, clean)
	end
	return true
end

-- One part back to how the Catalog makes it. Wheel flags go back to the drivetrain instead.
local function resetPart(part: BasePart)
	for _, spec in Properties.forPart(part) do
		if spec.type == "key" or spec.type == "blueprint" then
			part:SetAttribute(spec.name, nil)
		elseif spec.flag then
			part:SetAttribute("Manual", nil)
		else
			local default = Properties.defaultOf(part, spec)
			if default ~= nil then
				part:SetAttribute(spec.name, default)
			end
		end
	end
	Hinges.refresh(part)
	ModuleSetup.applyMass(part)
end

function PropertyEditor.reset(vehicle: Model, part: BasePart, plane: string?): (boolean, string?)
	if #Properties.forPart(part) == 0 then
		return false, "That part has no settings"
	end

	resetPart(part)
	for _, twin in twinsOf(vehicle, part, plane) do
		resetPart(twin)
	end
	-- wheels just handed back to the drivetrain get their Driven / Steers worked out again
	Drivetrain.refresh(vehicle)
	return true
end

return PropertyEditor
