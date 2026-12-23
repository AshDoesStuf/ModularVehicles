--[[
	Inspector
	Client side of the Properties tab: keeps track of the selected parts, outlines them, and sends setting
	changes to the server. The server decides what is allowed; this module only asks. It never keeps a
	copy of a value: the panel reads the part's attributes itself, so what it shows is what the server
	(and the physics) really has.

	  Inspector.init(gui, getMirror)     gui = BuildUI's ScreenGui (the outline lives there); getMirror returns
	                                     false, or the plane changes are mirrored across (see Mirror)
	  Inspector.begin / update / finish  click or drag a box (see BoxSelect); a joint's head selects its base
	  Inspector.clear() / .selected()
	  Inspector.set(parts, name, value)  ask for one setting to change
	  Inspector.nudge(parts, spec, dir)  one step up (1) or down (-1)
	  Inspector.toggle(parts, spec)      flip an on / off setting
	  Inspector.reset(parts)             every setting back to its Catalog value

	The parts are always passed in, not taken from the selection: a value typed into a box is sent when the box
	loses focus, which can be the moment another part is clicked.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Properties = require(Shared.Properties)
local Remotes = require(Shared.Remotes)

local BoxSelect = require(script.Parent.BoxSelect)

local Inspector = {}

local getMirror: () -> any -- false, or the plane to mirror changes across (see Mirror)
local picker
local current: { BasePart } = {}

-- A joint is two parts and its settings are on the base, so clicking the head means the base
local function settingsPart(part: BasePart): BasePart
	if part:GetAttribute("Kind") == "hingehead" then
		local link = part:FindFirstChild("Base")
		local base = link and link:IsA("ObjectValue") and link.Value
		if base and base:IsA("BasePart") then
			return base
		end
	end
	return part
end

-- What a change tells the server about mirroring: false, or the plane
local function mirrorArg(): any
	return if getMirror ~= nil then getMirror() else false
end

-- Any placed part, not the core or its seat; a joint's head counts as its base
local function selectable(_vehicle: Model, part: BasePart): BasePart?
	local target = settingsPart(part)
	return if (target:GetAttribute("Uid") or 0) > 1 then target else nil
end

function Inspector.init(gui: ScreenGui, mirrorGetter: () -> any)
	getMirror = mirrorGetter
	picker = BoxSelect.new(gui, Color3.fromRGB(240, 170, 80), selectable)
end

-- The selected parts (ones removed since are dropped)
function Inspector.selected(): { BasePart }
	for index = #current, 1, -1 do
		if not current[index]:IsDescendantOf(workspace) then
			table.remove(current, index)
		end
	end
	return current
end

function Inspector.begin(vehicle: Model, hitPart: BasePart?)
	picker:begin(vehicle, hitPart)
end

function Inspector.update(vehicle: Model, aim: (Model) -> RaycastResult?)
	picker:update(vehicle, aim, false, Inspector.selected())
end

-- Left button up. A plain click or box replaces the selection; with `add` held, a box adds to it and a
-- click adds or takes away the one part.
function Inspector.finish(add: boolean)
	local parts, boxed = picker:finish()
	if not parts then
		return
	end
	-- a new table each time, so the panel can tell the selection changed
	local nextSelection = if add then table.clone(Inspector.selected()) else {}
	for _, part in parts do
		local index = table.find(nextSelection, part)
		if not index then
			table.insert(nextSelection, part)
		elseif not boxed then
			table.remove(nextSelection, index)
		end
	end
	current = nextSelection
end

function Inspector.cancel()
	if picker then
		picker:cancel()
	end
end

function Inspector.clear()
	current = {}
	Inspector.cancel()
end

-- The panel passes the parts that have the setting; only those are sent
function Inspector.set(parts: { BasePart }, name: string, value: any)
	Remotes.SetProperty:FireServer(parts, name, value, mirrorArg())
end

-- Each part steps from its own value, all in one request
function Inspector.nudge(parts: { BasePart }, spec: Properties.Spec, direction: number)
	local targets, values = {}, {}
	for _, part in parts do
		local own = Properties.find(part, spec.name)
		local value = own and Properties.nudge(own, Properties.valueOf(part, own), direction)
		if value ~= nil then
			table.insert(targets, part)
			table.insert(values, value)
		end
	end
	if #targets > 0 then
		Inspector.set(targets, spec.name, values)
	end
end

-- All on already: turn them off. Otherwise (off or mixed) turn them all on.
function Inspector.toggle(parts: { BasePart }, spec: Properties.Spec)
	local allOn = true
	for _, part in parts do
		allOn = allOn and Properties.valueOf(part, spec) == true
	end
	Inspector.set(parts, spec.name, not allOn)
end

function Inspector.reset(parts: { BasePart })
	Remotes.ResetProperties:FireServer(parts, mirrorArg())
end

return Inspector
