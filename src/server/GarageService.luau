--[[
	GarageService
	The server side of the Garage panel: picking between a player's vehicles, saving and spawning
	blueprints, and remote control. Like BuildService this is a trust boundary: every argument is
	checked, and a player can only ever touch their own vehicles and blueprints.

	The Garage panel is told about every change with one message (`VehicleList`): the player's
	vehicles, their saved blueprints and the limits. It is a snapshot, never a diff.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local Remotes = require(Shared.Remotes)
local RemoteLink = require(Shared.RemoteLink)
local MovePose = require(Shared.MovePose)
local Zones = require(Shared.Zones)

local Assembly = require(script.Parent.Assembly)
local Blueprint = require(script.Parent.Blueprint)
local Damage = require(script.Parent.Damage)
local Hitches = require(script.Parent.Hitches)
local BlueprintStore = require(script.Parent.BlueprintStore)
local VehicleService = require(script.Parent.VehicleService)
local ZoneService = require(script.Parent.ZoneService)

local GarageService = {}

local lastCall: { [Player]: { [string]: number } } = {}
local pushing: { [Player]: boolean } = {}

local MAX_NAME = 24

local function notify(player: Player, text: string)
	Remotes.Notify:FireClient(player, text)
end

-- True (and counts the call) when the player did this action less than `seconds` ago
local function limited(player: Player, action: string, seconds: number): boolean
	local times = lastCall[player]
	if not times then
		times = {}
		lastCall[player] = times
	end
	local now = os.clock()
	if now - (times[action] or 0) < seconds then
		return true
	end
	times[action] = now
	return false
end

-- A blueprint name a player typed: no control characters, no padding, 1 to MAX_NAME long
local function cleanName(value: any): string?
	if typeof(value) ~= "string" then
		return nil
	end
	local name = value:gsub("%c", ""):match("^%s*(.-)%s*$")
	if not name or #name < 1 or #name > MAX_NAME then
		return nil
	end
	return name
end

-- Sends the player's Garage panel the whole picture. Bursts of changes become one message.
local function pushState(player: Player)
	if pushing[player] then
		return
	end
	pushing[player] = true
	task.defer(function()
		pushing[player] = nil
		if player.Parent == nil then
			return
		end

		local active = VehicleService.get(player)
		local vehicles = {}
		for _, vehicle in VehicleService.list(player) do
			local body = Catalog.bodyDef(vehicle:GetAttribute("BodyId"))
			local id = vehicle:GetAttribute("VehicleId")
			table.insert(vehicles, {
				id = id,
				name = `{if body then body.Name else "Vehicle"} #{id}`,
				active = vehicle == active,
				seat = vehicle:GetAttribute("HasSeat") ~= false,
				remote = vehicle:GetAttribute("RemoteBy") == player.UserId,
				canRemote = RemoteLink.range(vehicle) ~= nil, -- it carries an RC Receiver
				parts = Assembly.countParts(vehicle),
			})
		end

		-- the first time this reads the DataStore, which takes a moment
		local blueprints, persistent = BlueprintStore.list(player)
		if player.Parent == nil then
			return
		end
		Remotes.VehicleList:FireClient(player, {
			vehicles = vehicles,
			blueprints = blueprints,
			max = Config.Vehicles.MaxPerPlayer,
			maxBlueprints = Config.Vehicles.MaxBlueprints,
			persistent = persistent,
		})
	end)
end

local function onSelect(player: Player, id: any)
	if typeof(id) ~= "number" or limited(player, "select", 0.1) then
		return
	end
	VehicleService.select(player, id)
end

local function onSave(player: Player, nameArg: any)
	if limited(player, "save", 1) then
		return
	end
	local name = cleanName(nameArg)
	if not name then
		notify(player, `Give the blueprint a name (up to {MAX_NAME} letters)`)
		return
	end
	local vehicle = VehicleService.get(player)
	if not vehicle then
		notify(player, "Select a vehicle to save first")
		return
	end
	if vehicle:GetAttribute("Building") ~= true then
		-- a blueprint is taken with every arm at rest, which is how a vehicle is in build mode
		notify(player, "Press B to enter build mode before saving")
		return
	end

	local data = Blueprint.serialize(vehicle)
	if Blueprint.partCount(data) == 0 then
		notify(player, "Nothing is built on that vehicle yet")
		return
	end
	local ok, reason = BlueprintStore.put(player, name, data)
	if not ok then
		notify(player, reason or "Couldn't save that")
		return
	end

	local _, persistent = BlueprintStore.list(player)
	notify(player, `Saved "{name}" ({Blueprint.partCount(data)} parts)` .. (if persistent then "" else " for this session only"))
	pushState(player)
end

local function onSpawnBlueprint(player: Player, nameArg: any)
	if limited(player, "spawnBlueprint", 1) then
		return
	end
	local name = cleanName(nameArg)
	local data = if name then BlueprintStore.get(player, name) else nil
	if type(data) ~= "table" or not Catalog.bodyDef(data.body) then
		notify(player, "That blueprint can't be found")
		return
	end

	local vehicle, reason, skipped = VehicleService.spawn(player, data.body, {
		seat = data.seat ~= false,
		blueprint = data,
		replace = false,
	})
	if not vehicle then
		notify(player, reason or "Couldn't spawn that")
	elseif skipped and skipped > 0 then
		notify(player, `{skipped} part{if skipped == 1 then "" else "s"} of that blueprint couldn't be rebuilt and were left out`)
	end
end

local function onDelete(player: Player, nameArg: any)
	local name = cleanName(nameArg)
	if name and BlueprintStore.delete(player, name) then
		pushState(player)
	end
end

local function onStartRemote(player: Player, idArg: any)
	if limited(player, "remote", 0.3) then
		return
	end
	local vehicle = if typeof(idArg) == "number" then VehicleService.find(player, idArg) else VehicleService.get(player)
	if not vehicle then
		notify(player, "Spawn a vehicle first")
		return
	end
	local ok, reason = VehicleService.startRemote(player, vehicle)
	if not ok then
		notify(player, reason or "Can't drive that by remote")
	end
end

-- The player's own vehicle they are sitting on (any of its seats), if any
local function riding(player: Player): Model?
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.Health > 0 and humanoid.SeatPart
	if not seat then
		return nil
	end
	for _, vehicle in VehicleService.list(player) do
		if seat:IsDescendantOf(vehicle) then
			return vehicle
		end
	end
	return nil
end

-- Brings the vehicle to the middle of the owner's workshop, with whoever is sitting on it
local function bringHome(player: Player, vehicle: Model): (boolean, string?)
	local zone = Zones.owned(player.UserId)
	local body = vehicle.PrimaryPart
	if not zone or not body then
		return false, "You don't have a workshop in this server"
	end
	Hitches.release(vehicle) -- moving in one go would yank a coupled trailer along

	local ignore: { Instance } = { player.Character :: Instance }
	for _, other in CollectionService:GetTagged(Config.Tags.Vehicle) do
		table.insert(ignore, other)
	end
	local look = zone.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z).Unit

	-- work out where it goes, then put it back: whoever simulates it has to do the real move
	local before = vehicle:GetPivot()
	local fits = MovePose.apply(vehicle, Zones.floorCentre(zone, ignore), forward, 0)
	local target = body.CFrame
	vehicle:PivotTo(before)
	if not fits then
		return false, "That vehicle doesn't fit in your workshop"
	end

	Damage.mute(vehicle, 1)
	if not body.Anchored and body:GetNetworkOwner() == player then
		Remotes.FlipVehicle:FireClient(player, vehicle, target)
	else
		vehicle:PivotTo(target)
		body.AssemblyLinearVelocity = Vector3.zero
		body.AssemblyAngularVelocity = Vector3.zero
	end
	return true
end

local function onToWorkshop(player: Player)
	if limited(player, "workshop", 2) then
		return
	end
	VehicleService.stopRemote(player) -- you are leaving, so let go of anything you are driving by remote
	local vehicle = riding(player)
	local ok, reason
	if vehicle then
		ok, reason = bringHome(player, vehicle)
	else
		ok, reason = ZoneService.teleport(player)
	end
	if not ok then
		notify(player, reason or "Can't teleport")
	end
end

function GarageService.init()
	Remotes.RequestVehicleList.OnServerEvent:Connect(pushState)
	Remotes.SelectVehicle.OnServerEvent:Connect(onSelect)
	Remotes.SaveBlueprint.OnServerEvent:Connect(onSave)
	Remotes.SpawnBlueprint.OnServerEvent:Connect(onSpawnBlueprint)
	Remotes.DeleteBlueprint.OnServerEvent:Connect(onDelete)
	Remotes.StartRemote.OnServerEvent:Connect(onStartRemote)
	Remotes.ToWorkshop.OnServerEvent:Connect(onToWorkshop)
	Remotes.StopRemote.OnServerEvent:Connect(VehicleService.stopRemote)

	VehicleService.onChanged(pushState)

	-- read each player's saved blueprints as they arrive, so the Garage opens without a wait
	local function preload(player: Player)
		task.spawn(BlueprintStore.load, player)
	end
	Players.PlayerAdded:Connect(preload)
	for _, player in Players:GetPlayers() do
		preload(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastCall[player] = nil
		pushing[player] = nil
	end)
end

return GarageService
