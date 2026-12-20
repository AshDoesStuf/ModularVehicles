--[[
	StandingLoad
	The client side of the "Players add weight" vehicle switch (shared/Settings, key "RiderMass"; the
	seated half lives in server/RiderMass).

	A character standing on a vehicle pushes down on it with its weight, a contact force. With the switch
	OFF this cancels that push: every frame the local player is standing on such a vehicle, an upward
	impulse of (character mass x gravity x dt) is applied to the part under their feet, at their feet.
	Walking, sliding and standing all still work, the vehicle just doesn't feel the player's weight.

	Only the local player's own character is handled, and only while THIS client is the one simulating the
	vehicle (that is the only case where the push exists: each client simulates its own character, and
	treats everyone else's physics as read-only). With the switch ON, or while seated (see
	server/RiderMass), this does nothing.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Settings = require(Shared.Settings)

local StandingLoad = {}

local KEY = "RiderMass"
local EXTRA_REACH = 2 -- studs of ray below the feet, so a moving or bouncing vehicle is still found

local player = Players.LocalPlayer
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

-- The vehicle Model this part belongs to, or nil
local function vehicleOf(part: Instance): Model?
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if CollectionService:HasTag(model, Config.Tags.Vehicle) then
			return model
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

local function onStep(dt: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	if humanoid.SeatPart ~= nil or humanoid.FloorMaterial == Enum.Material.Air then
		return -- seated (handled by server/RiderMass) or not standing on anything
	end

	rayParams.FilterDescendantsInstances = { character }
	local reach = humanoid.HipHeight + root.Size.Y / 2 + EXTRA_REACH
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), rayParams)
	if not hit then
		return
	end

	local vehicle = vehicleOf(hit.Instance)
	if not vehicle or Settings.get(vehicle, KEY) then
		return
	end

	local floorRoot = hit.Instance.AssemblyRootPart
	if not floorRoot or floorRoot.Anchored then
		return
	end
	-- only the client that simulates the vehicle feels the player's weight, so only it cancels it
	if floorRoot.ReceiveAge > 0 then
		return
	end

	local weight = root.AssemblyMass * workspace.Gravity
	floorRoot:ApplyImpulseAtPosition(Vector3.new(0, weight * dt, 0), hit.Position)
end

function StandingLoad.init()
	RunService.Heartbeat:Connect(onStep)
end

return StandingLoad
