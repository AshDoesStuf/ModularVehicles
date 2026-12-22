--[[
	PvP
	Each player opts in (player attribute "PvP"). Another player's vehicle or debris can only damage
	you when both of you have it on. It can't be switched off for a few seconds after a fight.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local PvP = {}

local OFF_DELAY = 10 -- seconds after a fight before it can be switched off
local FIGHT_SPEED = 10 -- studs/s of closing speed for a touch to count as fighting

local lastFight: { [Player]: number } = {}

-- the user id behind a part: its vehicle's owner, or whose vehicle the debris came off
local function ownerOf(part: BasePart): number?
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if CollectionService:HasTag(model, Config.Tags.Vehicle) then
			return model:GetAttribute("OwnerId")
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return part:GetAttribute("OwnerId")
end

-- May `other` damage this part of `vehicle`?
function PvP.allows(vehicle: Model, part: BasePart, other: BasePart): boolean
	local attackerId = ownerOf(other)
	local victimId = vehicle:GetAttribute("OwnerId")
	if attackerId == nil or attackerId == victimId then
		return true -- the world, or your own things
	end
	local attacker = Players:GetPlayerByUserId(attackerId)
	local victim = Players:GetPlayerByUserId(victimId)
	if not (attacker and victim and attacker:GetAttribute("PvP") and victim:GetAttribute("PvP")) then
		return false
	end
	if (part.AssemblyLinearVelocity - other.AssemblyLinearVelocity).Magnitude > FIGHT_SPEED then
		lastFight[attacker], lastFight[victim] = os.clock(), os.clock()
	end
	return true
end

function PvP.init()
	Remotes.SetPvP.OnServerEvent:Connect(function(player, on)
		if typeof(on) ~= "boolean" then
			return
		end
		local wait = OFF_DELAY - (os.clock() - (lastFight[player] or -math.huge))
		if not on and wait > 0 then
			Remotes.Notify:FireClient(player, `You can turn PvP off in {math.ceil(wait)}s`)
			return
		end
		player:SetAttribute("PvP", on)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastFight[player] = nil
	end)
end

return PvP
