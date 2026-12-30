--[[
	LoaderPreview
	Build mode: a see-through box on the Loader showing how much room the picked blueprint will take.

	  LoaderPreview.init()
	  LoaderPreview.update(vehicle)   every frame; nil hides it
	  LoaderPreview.blueprints        the saved blueprints, as the server last listed them
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Docking = require(Shared.Docking)
local Remotes = require(Shared.Remotes)

local LoaderPreview = {}

LoaderPreview.blueprints = {} :: { any }

local box: Part? = nil

local function create(): Part
	local part = Instance.new("Part")
	part.Name = "LoaderPreview"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Color = Color3.fromRGB(80, 200, 230)
	part.Material = Enum.Material.ForceField
	part.Transparency = 0.5

	local outline = Instance.new("SelectionBox")
	outline.Adornee = part
	outline.Color3 = part.Color
	outline.LineThickness = 0.05
	outline.Parent = part
	return part
end

function LoaderPreview.update(vehicle: Model?)
	local loader
	if vehicle then
		for _, child in vehicle:GetChildren() do
			if child:IsA("BasePart") and child:GetAttribute("Kind") == "loader" then
				loader = child
				break
			end
		end
	end
	local name = loader and loader:GetAttribute("Payload")
	local dock
	for _, blueprint in LoaderPreview.blueprints do
		if blueprint.name == name then
			dock = blueprint.dock
			break
		end
	end
	local body = vehicle and vehicle.PrimaryPart
	if not loader or not dock or not body then
		if box then
			box.Parent = nil
		end
		return
	end

	local part = box or create()
	box = part
	local pose = Docking.pose(loader.CFrame, loader.Size, body.CFrame, dock, loader:GetAttribute("Turn") or 0)
	part.CFrame, part.Size = Docking.box(pose, dock)
	part.Parent = workspace.CurrentCamera
end

function LoaderPreview.init()
	Remotes.VehicleList.OnClientEvent:Connect(function(state)
		LoaderPreview.blueprints = state.blueprints
	end)
	Remotes.RequestVehicleList:FireServer()
end

return LoaderPreview
