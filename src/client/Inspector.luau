--[[
	Inspector
	Client side of the Properties tab: keeps track of the selected part, outlines it, and sends setting
	changes to the server. The server decides what is allowed; this module only asks. It never keeps a
	copy of a value: the panel reads the part's attributes itself, so what it shows is what the server
	(and the physics) really has.

	  Inspector.init(gui, getMirror)     gui = BuildUI's ScreenGui (the outline lives there); getMirror returns
	                                     false, or the plane changes are mirrored across (see Mirror)
	  Inspector.select(part)             a joint's head selects its base, where the settings live
	  Inspector.clear() / .selected()
	  Inspector.set(part, name, value)   ask for one setting to change
	  Inspector.nudge(part, spec, dir)   one step up (1) or down (-1)
	  Inspector.toggle(part, spec)       flip an on / off setting
	  Inspector.reset(part)              every setting back to its Catalog value

	The part is always passed in, not taken from the selection: a value typed into a box is sent when the box
	loses focus, which can be the moment another part is clicked.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Properties = require(Shared.Properties)
local Remotes = require(Shared.Remotes)

local Inspector = {}

local getMirror: () -> any -- false, or the plane to mirror changes across (see Mirror)
local outline: Highlight
local current: BasePart? = nil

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

function Inspector.init(gui: ScreenGui, mirrorGetter: () -> any)
	getMirror = mirrorGetter

	outline = Instance.new("Highlight")
	outline.Name = "InspectOutline"
	outline.FillTransparency = 0.8
	outline.FillColor = Color3.fromRGB(240, 170, 80)
	outline.OutlineColor = Color3.fromRGB(255, 255, 255)
	outline.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	outline.Enabled = false
	outline.Parent = gui
end

function Inspector.select(part: BasePart)
	current = settingsPart(part)
	outline.Adornee = current
	outline.Enabled = true
end

function Inspector.clear()
	current = nil
	if outline then
		outline.Adornee = nil
		outline.Enabled = false
	end
end

-- The selected part, or nil (also when it has been removed since)
function Inspector.selected(): BasePart?
	if current and not current:IsDescendantOf(workspace) then
		Inspector.clear()
	end
	return current
end

function Inspector.set(part: BasePart, name: string, value: any)
	Remotes.SetProperty:FireServer(part, name, value, mirrorArg())
end

function Inspector.nudge(part: BasePart, spec: Properties.Spec, direction: number)
	local value = Properties.nudge(spec, Properties.valueOf(part, spec), direction)
	if value ~= nil then
		Inspector.set(part, spec.name, value)
	end
end

function Inspector.toggle(part: BasePart, spec: Properties.Spec)
	Inspector.set(part, spec.name, Properties.valueOf(part, spec) ~= true)
end

function Inspector.reset(part: BasePart)
	Remotes.ResetProperties:FireServer(part, mirrorArg())
end

return Inspector
