--[[
	Remotes
	One place that owns every RemoteEvent. The server creates them on first require;
	the client waits for them. Usage:  Remotes.Place:FireServer(...)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	"SpawnBody", -- client -> server (bodyId)
	"Place", -- client -> server (itemId, hitPart, position, normal, mirror, turns)
	"Remove", -- client -> server (part)
	"EditBlock", -- client -> server ("resize"|"rotate"|"scale"|"move"|"dragto", part, mirror, a, b, c)
	"SetDrivetrain", -- client -> server (mode)
	"ToggleFlag", -- client -> server (wheel, "Driven" | "Steers")
	"SetBuilding", -- client -> server (bool) anchors the vehicle while building
	"TransformVehicle", -- client -> server ("to", Vector3) | ("rotate", degrees) | ("lift", studs)
	"EnterVehicle", -- client -> server
	"ResetVehicle", -- client -> server
	"DestroyVehicle", -- client -> server
	"Notify", -- server -> client (text)
}

local folder
if RunService:IsServer() then
	folder = ReplicatedStorage:FindFirstChild("VehicleRemotes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "VehicleRemotes"
		for _, name in NAMES do
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
		folder.Parent = ReplicatedStorage
	end
else
	folder = ReplicatedStorage:WaitForChild("VehicleRemotes")
end

return setmetatable({}, {
	__index = function(_, name)
		return folder:WaitForChild(name)
	end,
})