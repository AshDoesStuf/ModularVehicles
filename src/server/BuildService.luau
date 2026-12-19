--[[
	BuildService
	Connects every remote to the vehicle logic. This is the trust boundary: nothing a client sends
	is believed until it has been type-checked, matched to the sender's own vehicle, and
	range / rate checked. Actual building lives in Assembly, lifecycle in VehicleService.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local Placement = require(Shared.Placement)
local Drivetrain = require(Shared.Drivetrain)
local Remotes = require(Shared.Remotes)

local Assembly = require(script.Parent.Assembly)
local BlockEditor = require(script.Parent.BlockEditor)
local VehicleService = require(script.Parent.VehicleService)

local BuildService = {}

local lastAction: { [Player]: number } = {}
local lastEdit: { [Player]: number } = {}

local function notify(player: Player, text: string)
	Remotes.Notify:FireClient(player, text)
end

local function isFiniteVector(value: any): boolean
	return typeof(value) == "Vector3" and value.X == value.X and value.Y == value.Y and value.Z == value.Z
end

local function throttled(player: Player): boolean
	local now = os.clock()
	if now - (lastAction[player] or 0) < Config.Build.PlaceCooldown then
		return true
	end
	lastAction[player] = now
	return false
end

-- Block edits have their own, shorter cooldown: dragging a handle sends a steady stream of them
local function editThrottled(player: Player): boolean
	local now = os.clock()
	if now - (lastEdit[player] or 0) < Config.Build.EditCooldown then
		return true
	end
	lastEdit[player] = now
	return false
end

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < 1e5
end

local function isAxis(value: any): boolean
	return value == "X" or value == "Y" or value == "Z"
end

local function inReach(player: Player, position: Vector3): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and (root.Position - position).Magnitude <= Config.Build.ReachDistance
end

-- The sender's vehicle, but only while it is in build mode.
local function buildingVehicle(player: Player): Model?
	local vehicle = VehicleService.get(player)
	if vehicle and vehicle:GetAttribute("Building") then
		return vehicle
	end
	return nil
end

-- A BasePart argument that really is part of the given vehicle
local function ownPart(vehicle: Model, value: any): BasePart?
	if typeof(value) == "Instance" and value:IsA("BasePart") and value:IsDescendantOf(vehicle) then
		return value
	end
	return nil
end

local function onSpawnBody(player: Player, bodyId: any)
	if typeof(bodyId) ~= "string" or not Catalog.Bodies[bodyId] or throttled(player) then
		return
	end
	VehicleService.spawn(player, bodyId)
end

local function onPlace(
	player: Player,
	itemId: any,
	hitPart: any,
	position: any,
	normal: any,
	mirror: any,
	turnsArg: any
)
	if typeof(itemId) ~= "string" or not Catalog.Items[itemId] then
		return
	end
	if not isFiniteVector(position) or not isFiniteVector(normal) or normal.Magnitude < 0.5 then
		return
	end
	-- presses of the turn key (Placement wraps it for the item): anything that isn't a clean number
	-- just means "not turned"
	local turns = 0
	if typeof(turnsArg) == "number" and turnsArg == turnsArg and math.abs(turnsArg) < 1000 then
		turns = math.floor(turnsArg)
	end
	local vehicle = buildingVehicle(player)
	if not vehicle or throttled(player) then
		return
	end
	local part = ownPart(vehicle, hitPart)
	if not part or not Placement.hitIsPlausible(part, position) then
		return
	end
	if not inReach(player, position) then
		notify(player, "Too far away")
		return
	end

	local ok, reason = Assembly.place(vehicle, itemId, part, position, normal, turns)
	if not ok then
		notify(player, reason or "Can't place that here")
		return
	end

	if mirror == true and Catalog.Items[itemId].Mirrorable then
		local mirrorPart, mirrorPos, mirrorNormal = Placement.mirrorHit(vehicle, position, normal)
		if mirrorPart then
			local mirrorOk, mirrorReason =
				Assembly.place(vehicle, itemId, mirrorPart, mirrorPos, mirrorNormal, turns)
			if not mirrorOk then
				notify(player, "Mirror: " .. (mirrorReason or "can't place"))
			end
		end
	end
end

local function onRemove(player: Player, target: any)
	local vehicle = buildingVehicle(player)
	if not vehicle then
		return
	end
	local part = ownPart(vehicle, target)
	local kind = part and part:GetAttribute("Kind")
	if not part or kind == nil or kind == "body" or kind == "seat" then
		return
	end
	local lost = Assembly.remove(vehicle, part)
	if lost > 0 then
		notify(player, `{lost} loose part{if lost == 1 then "" else "s"} fell off`)
	end
end

-- Resize / rotate / scale a block, or move any placed part. Arguments after `mirror` depend on `kind`:
--   resize: axis, sign (which face: 1 or -1), extent (the size that face is dragged to)
--   rotate: axis
--   scale:  factor (2 or 0.5)
--   move:   axis, sign (+1 or -1): one grid cell; the part carries whatever hangs off it
--   dragto: axis, target (centre position along that axis, in the core's space)
local function onEditBlock(player: Player, kind: any, target: any, mirror: any, a: any, b: any, c: any)
	local vehicle = buildingVehicle(player)
	if not vehicle or editThrottled(player) then
		return
	end
	local part = ownPart(vehicle, target)
	if not part then
		return
	end

	-- `flip` is true when the edit is being copied to the mirror twin on the other side
	local edit: (BasePart, boolean) -> (boolean, string?)
	if kind == "move" then
		if not isAxis(a) or (b ~= 1 and b ~= -1) or (part:GetAttribute("Uid") or 0) <= 1 then
			return
		end
		edit = function(block, flip)
			return BlockEditor.move(vehicle, block, a, if flip and a == "X" then -b else b)
		end
	elseif kind == "dragto" then
		if not isAxis(a) or not isFiniteNumber(b) or (part:GetAttribute("Uid") or 0) <= 1 then
			return
		end
		edit = function(block, flip)
			return BlockEditor.moveTo(vehicle, block, a, if flip and a == "X" then -b else b)
		end
	elseif kind == "resize" then
		if not isAxis(a) or (b ~= 1 and b ~= -1) or not isFiniteNumber(c) then
			return
		end
		edit = function(block, flip)
			return BlockEditor.resize(vehicle, block, a, if flip and a == "X" then -b else b, c)
		end
	elseif kind == "rotate" then
		if not isAxis(a) then
			return
		end
		edit = function(block)
			return BlockEditor.rotate(vehicle, block, a)
		end
	elseif kind == "scale" then
		if a ~= 2 and a ~= 0.5 then
			return
		end
		edit = function(block)
			return BlockEditor.scale(vehicle, block, a)
		end
	else
		return
	end

	if kind ~= "move" and kind ~= "dragto" and part:GetAttribute("Kind") ~= "block" then
		notify(player, "Only blocks can be resized, rotated or scaled")
		return
	end

	if not inReach(player, part.Position) then
		notify(player, "Too far away")
		return
	end

	local twin = if mirror == true then BlockEditor.twinOf(vehicle, part) else nil
	local ok, reason = edit(part, false)
	if not ok then
		notify(player, reason or "Can't edit that")
		return
	end
	if twin then
		local twinOk, twinReason = edit(twin, true)
		if not twinOk then
			notify(player, "Mirror: " .. (twinReason or "can't edit"))
		end
	end
end

local function onSetDrivetrain(player: Player, mode: any)
	local vehicle = VehicleService.get(player)
	if vehicle and table.find(Catalog.DrivetrainModes, mode) then
		Drivetrain.setMode(vehicle, mode)
	end
end

local function onToggleFlag(player: Player, target: any, flag: any)
	local vehicle = buildingVehicle(player)
	if not vehicle or (flag ~= "Driven" and flag ~= "Steers") then
		return
	end
	local wheel = ownPart(vehicle, target)
	if wheel and wheel:GetAttribute("Kind") == "wheel" then
		wheel:SetAttribute(flag, not wheel:GetAttribute(flag))
		-- set by hand: Drivetrain.refresh leaves this wheel's flags alone from now on
		wheel:SetAttribute("Manual", true)
	end
end

local function onSetBuilding(player: Player, building: any)
	local vehicle = VehicleService.get(player)
	if vehicle and typeof(building) == "boolean" then
		VehicleService.setBuilding(vehicle, building)
	end
end

local function onTransform(player: Player, kind: any, value: any)
	if kind == "rotate" or kind == "lift" then
		if typeof(value) ~= "number" or value ~= value then
			return
		end
	elseif kind == "to" then
		if not isFiniteVector(value) then
			return
		end
	else
		return
	end
	if not throttled(player) then
		VehicleService.transform(player, kind, value)
	end
end

local function onEnter(player: Player)
	local ok, reason = VehicleService.enter(player)
	if not ok then
		notify(player, reason or "Can't enter")
	end
end

function BuildService.init()
	Remotes.SpawnBody.OnServerEvent:Connect(onSpawnBody)
	Remotes.Place.OnServerEvent:Connect(onPlace)
	Remotes.Remove.OnServerEvent:Connect(onRemove)
	Remotes.EditBlock.OnServerEvent:Connect(onEditBlock)
	Remotes.SetDrivetrain.OnServerEvent:Connect(onSetDrivetrain)
	Remotes.ToggleFlag.OnServerEvent:Connect(onToggleFlag)
	Remotes.SetBuilding.OnServerEvent:Connect(onSetBuilding)
	Remotes.TransformVehicle.OnServerEvent:Connect(onTransform)
	Remotes.EnterVehicle.OnServerEvent:Connect(onEnter)
	Remotes.ResetVehicle.OnServerEvent:Connect(VehicleService.reset)
	Remotes.DestroyVehicle.OnServerEvent:Connect(VehicleService.destroy)

	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastAction[player] = nil
		lastEdit[player] = nil
	end)
end

return BuildService