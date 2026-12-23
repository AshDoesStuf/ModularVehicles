--[[
	ZoneService
	Hands each player one build zone while they are in the server, and spawns them in it.
	Zones are given out in name order (Workshop01, Workshop02, ...).

	A zone may have a child part or Attachment called "Spawn" to say where its owner appears;
	without one they appear in the middle of the floor.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local Zones = require(Shared.Zones)

local ZoneService = {}

-- A zone is only a volume: invisible, and nothing collides with it or aims at it
local function prepare(zone: Instance)
	if not zone:IsA("BasePart") then
		return
	end
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.CastShadow = false
	zone.Transparency = 1
end

local function assign(player: Player)
	if Zones.owned(player.UserId) then
		return
	end
	local zones = Zones.list()
	table.sort(zones, function(a, b)
		return a.Name < b.Name
	end)
	for _, zone in zones do
		if zone:GetAttribute("OwnerId") == nil then
			zone:SetAttribute("OwnerId", player.UserId)
			return
		end
	end
	if #zones > 0 then
		Remotes.Notify:FireClient(player, "All build zones are taken: you can't build in this server")
	end
end

local function moveToZone(player: Player, character: Model)
	local zone = Zones.owned(player.UserId)
	if not zone or not character:WaitForChild("HumanoidRootPart", 10) then
		return
	end
	task.wait() -- let Roblox finish its own spawn placement first
	local spot = zone:FindFirstChild("Spawn")
	local position
	if spot and spot:IsA("BasePart") then
		position = spot.Position
	elseif spot and spot:IsA("Attachment") then
		position = spot.WorldPosition
	else
		position = Zones.floorCentre(zone, { character })
	end
	character:PivotTo(CFrame.new(position + Vector3.new(0, 4, 0)) * zone.CFrame.Rotation)
end

-- Puts the player back in their workshop. False, plus a reason to show them, when that can't be done.
function ZoneService.teleport(player: Player): (boolean, string?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not Zones.owned(player.UserId) then
		return false, "You don't have a workshop in this server"
	end
	if not character or not humanoid or humanoid.Health <= 0 then
		return false, "You can't teleport right now"
	end
	local seat = humanoid.SeatPart
	if seat then
		-- get out first, or the seat's weld would bring the vehicle along
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
		humanoid.Sit = false
		task.wait(0.1)
	end
	moveToZone(player, character)
	return true
end

local function join(player: Player)
	assign(player)
	if Config.Zones.SpawnPlayers then
		player.CharacterAdded:Connect(function(character)
			moveToZone(player, character)
		end)
		if player.Character then
			task.spawn(moveToZone, player, player.Character)
		end
	end
end

function ZoneService.init()
	for _, zone in Zones.list() do
		zone:SetAttribute("OwnerId", nil)
		prepare(zone)
	end
	CollectionService:GetInstanceAddedSignal(Config.Tags.Zone):Connect(prepare)

	Players.PlayerAdded:Connect(join)
	for _, player in Players:GetPlayers() do
		task.spawn(join, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local zone = Zones.owned(player.UserId)
		if zone then
			zone:SetAttribute("OwnerId", nil)
			-- hand it to somebody who has been waiting
			for _, other in Players:GetPlayers() do
				if other ~= player and not Zones.owned(other.UserId) then
					assign(other)
					Remotes.Notify:FireClient(other, "A build zone is free: it's yours now")
					break
				end
			end
		end
	end)
end

return ZoneService
