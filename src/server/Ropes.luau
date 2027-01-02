--[[
	Ropes
	A RopeConstraint between each pair of rope anchors, made outside build mode. It only pulls, once it
	is tight, so it matters between things that can move apart: a frame and an arm on a joint, or two arms.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Links = require(Shared.Links)

local VehicleWatch = require(script.Parent.VehicleWatch)

local Ropes = {}

local function clear(vehicle: Model)
	for _, child in vehicle:GetChildren() do
		if child:GetAttribute("Kind") == "ropeend" then
			for _, name in { "Rope", "RopeStart", "RopeFinish" } do
				local old = child:FindFirstChild(name)
				if old then
					old:Destroy()
				end
			end
		end
	end
end

local function attachment(parent: BasePart, name: string): Attachment
	local made = Instance.new("Attachment")
	made.Name = name
	made.Parent = parent
	return made
end

local function build(vehicle: Model)
	clear(vehicle)
	for _, pair in Links.pairs(vehicle, "ropeend", "ropeend") do
		local first, second = pair[1], pair[2]
		local rope = Instance.new("RopeConstraint")
		rope.Name = "Rope"
		rope.Attachment0 = attachment(first, "RopeStart")
		rope.Attachment1 = attachment(second, "RopeFinish")
		rope.Length = (first.Position - second.Position).Magnitude + (first:GetAttribute("Slack") or 0)
		rope.Visible = true
		rope.Thickness = Config.Hitch.RopeThickness
		rope.Color = BrickColor.new("Dark stone grey")
		rope.Parent = first

		-- an end that is blown off or released lets go
		local function detached()
			if first.Parent ~= vehicle or second.Parent ~= vehicle then
				rope:Destroy()
			end
		end
		first.AncestryChanged:Connect(detached)
		second.AncestryChanged:Connect(detached)
	end
end

function Ropes.init()
	VehicleWatch.run(build, clear)
end

return Ropes
