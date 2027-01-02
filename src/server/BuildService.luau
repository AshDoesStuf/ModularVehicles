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
local Grid = require(Shared.Grid)
local Links = require(Shared.Links)
local Materials = require(Shared.Materials)
local Mirror = require(Shared.Mirror)
local Remotes = require(Shared.Remotes)
local Zones = require(Shared.Zones)

local Assembly = require(script.Parent.Assembly)
local BlockEditor = require(script.Parent.BlockEditor)
local Builds = require(script.Parent.Builds)
local LinkPlacer = require(script.Parent.LinkPlacer)
local Loader = require(script.Parent.Loader)
local Sounds = require(script.Parent.Sounds)
local Structure = require(script.Parent.Structure)
local Hinges = require(script.Parent.Hinges)
local PropertyEditor = require(script.Parent.PropertyEditor)
local VehicleService = require(script.Parent.VehicleService)

local BuildService = {}

local lastAction: { [Player]: number } = {}
local lastEdit: { [Player]: number } = {}
local lastTransform: { [Player]: { [string]: number } } = {}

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

-- Moving the vehicle gets its own, shorter cooldown per kind: dragging it sends a steady stream
local function transformThrottled(player: Player, kind: string): boolean
	local now = os.clock()
	local times = lastTransform[player]
	if not times then
		times = {}
		lastTransform[player] = times
	end
	if now - (times[kind] or 0) < Config.Move.DragCooldown then
		return true
	end
	times[kind] = now
	return false
end

local MAX_SELECTION = 500 -- parts one move message may name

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

-- One click, one action: each kind has its own cooldown so different tools don't block each other
local function clickThrottled(player: Player, kind: string): boolean
	local times = lastTransform[player]
	if not times then
		times = {}
		lastTransform[player] = times
	end
	local now = os.clock()
	if now - (times[kind] or 0) < Config.Build.PlaceCooldown then
		return true
	end
	times[kind] = now
	return false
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

-- `seat` and `replace` both default to true (what the build palette's core buttons send): a new vehicle
-- with a seat that takes the place of the active one. The Garage sends replace = false to add another.
local function onSpawnBody(player: Player, bodyId: any, seat: any, replace: any)
	if typeof(bodyId) ~= "string" or not Catalog.Bodies[bodyId] or throttled(player) then
		return
	end
	local vehicle, reason = VehicleService.spawn(player, bodyId, { seat = seat ~= false, replace = replace ~= false })
	if not vehicle and reason then
		notify(player, reason)
	end
end

-- Free building: a part clicked onto the ground starts a new build
local function onStartBuild(player: Player, itemId: any, position: any, turns: any, snapArg: any, materialArg: any, paintArg: any)
	if typeof(itemId) ~= "string" or not Catalog.Items[itemId] or Links.spec(itemId) or not isFiniteVector(position) or throttled(player) then
		return
	end
	if typeof(turns) ~= "number" or turns ~= turns or math.abs(turns) >= 1000 then
		turns = 0
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not inReach(player, position) then
		notify(player, "Too far away")
		return
	end
	local result = Placement.resolveStart(player.UserId, itemId, position, root.CFrame.LookVector, turns, Grid.sanitize(snapArg))
	if not result.valid then
		notify(player, result.reason)
		return
	end
	local vehicle, reason = VehicleService.spawn(player, "free", {
		seat = false,
		replace = false,
		at = { cframe = result.frame, size = result.size },
	})
	if not vehicle then
		if reason then
			notify(player, reason)
		end
		return
	end
	Assembly.first(vehicle, itemId, result.cframe, Materials.sanitize(materialArg), Materials.sanitizePaint(paintArg))
	Sounds.play("Place", position)
	local refused = Builds.join(player, vehicle)
	if refused then
		notify(player, refused)
	end
end

local function onPlace(
	player: Player,
	itemId: any,
	hitPart: any,
	position: any,
	normal: any,
	mirror: any,
	turnsArg: any,
	snapArg: any,
	materialArg: any,
	paintArg: any
)
	local materialId = Materials.sanitize(materialArg)
	local paint = Materials.sanitizePaint(paintArg)
	if typeof(itemId) ~= "string" or not Catalog.Items[itemId] or Links.spec(itemId) then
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
	-- the grid the player was using (size, or 0 = free, and where it starts): only allowed values get through
	local snap = Grid.sanitize(snapArg)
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

	-- `mirror` is false or a plane (see Mirror). The copies are worked out first, while the
	-- vehicle is still as the player saw it
	local copies, missing = Mirror.targets(vehicle, itemId, part, position, normal, turns, Mirror.normalize(mirror), snap)

	local ok, reason = Assembly.place(vehicle, itemId, part, position, normal, turns, snap, materialId, paint)
	if not ok then
		notify(player, reason or "Can't place that here")
		return
	end
	Sounds.play("Place", position)

	for _, copy in copies do
		local copyOk, copyReason = Assembly.place(vehicle, itemId, copy.host, copy.position, copy.normal, copy.turns, snap, materialId, paint)
		if not copyOk then
			notify(player, "Mirror: " .. (copyReason or "can't place"))
		end
	end
	if missing then
		notify(player, "Mirror: " .. missing)
	end
	local refused = Builds.join(player, vehicle)
	if refused then
		notify(player, refused)
	end
end

-- One of the two clicks of a two-click item, checked like a single placement
local function readClick(vehicle: Model, value: any): Links.Click?
	if typeof(value) ~= "table" or not isFiniteVector(value.position) or not isFiniteVector(value.normal) then
		return nil
	end
	local part = ownPart(vehicle, value.part)
	if not part or value.normal.Magnitude < 0.5 or not Placement.hitIsPlausible(part, value.position) then
		return nil
	end
	return { part = part, position = value.position, normal = value.normal.Unit }
end

local function onPlaceLink(player: Player, itemId: any, firstArg: any, secondArg: any, snapArg: any)
	if typeof(itemId) ~= "string" or not Links.spec(itemId) then
		return
	end
	local vehicle = buildingVehicle(player)
	if not vehicle or throttled(player) then
		return
	end
	local first, second = readClick(vehicle, firstArg), readClick(vehicle, secondArg)
	if not first or not second then
		return
	end
	if not inReach(player, first.position) or not inReach(player, second.position) then
		notify(player, "Too far away")
		return
	end
	local ok, reason = LinkPlacer.place(vehicle, itemId, first, second, Grid.sanitize(snapArg))
	if not ok then
		notify(player, reason or "Can't place that here")
		return
	end
	Sounds.play("Place", second.position)
	local refused = Builds.join(player, vehicle)
	if refused then
		notify(player, refused)
	end
end

-- Removes a set of parts and their mirror twins, then splits the build once. (One at a time, the
-- first split could move the rest into another build before they were reached.)
local function removeParts(player: Player, vehicle: Model, targets: { BasePart }, mirror: any)
	-- everything to remove is worked out first, while it is all still where it was
	local plane = Mirror.normalize(mirror)
	local list, chosen = {}, {}
	local function add(part: BasePart)
		if not chosen[part] then
			chosen[part] = true
			table.insert(list, part)
			-- one end of a two-click ram or rope is no use alone: both go
			local partner = Links.partner(vehicle, part)
			if partner and not chosen[partner] then
				chosen[partner] = true
				table.insert(list, partner)
			end
		end
	end
	for _, target in targets do
		local part = ownPart(vehicle, target)
		if part and part:GetAttribute("Kind") == "hingehead" then
			-- the head can't be taken off its base: removing it removes the whole hinge
			part = Hinges.baseOf(part)
		end
		if not part then
			continue
		end
		local kind = part:GetAttribute("Kind")
		if kind == nil or kind == "body" or (kind == "seat" and part:GetAttribute("Uid") == 1) then
			continue -- the first part, and the seat that comes with a core, stay
		end
		add(part)
		for _, twin in Mirror.twins(vehicle, part, plane, true) do
			add(twin.part)
		end
	end
	if #list == 0 then
		return
	end
	if Builds.splitExceedsLimit(player, vehicle, list) then
		notify(player, "Removing that would leave you with too many separate vehicles")
		return
	end
	Sounds.play("Remove", list[1].Position) -- one for the lot, a dragged box included

	for _, part in list do
		if part:IsDescendantOf(vehicle) then
			Assembly.remove(vehicle, part)
		end
	end
	if Structure.isVirtual(vehicle) and Assembly.countParts(vehicle) == 0 then
		VehicleService.destroy(player, vehicle:GetAttribute("VehicleId"))
	else
		Builds.split(vehicle)
	end
end

local function onRemove(player: Player, target: any, mirror: any)
	local vehicle = buildingVehicle(player)
	if not vehicle then
		return
	end
	local part = ownPart(vehicle, target)
	if not part or clickThrottled(player, "remove") then
		return
	end
	if part:GetAttribute("Kind") == "body" then
		-- the first part holds everything else: it can only go once it is alone
		if Assembly.countParts(vehicle) == 0 and not vehicle:FindFirstChild("DriverSeat") then
			VehicleService.destroy(player, vehicle:GetAttribute("VehicleId"))
		else
			notify(player, "Remove the other parts first, or use Destroy vehicle")
		end
		return
	end
	removeParts(player, vehicle, { part }, mirror)
end

local function onRemoveMany(player: Player, targets: any, mirror: any)
	local vehicle = buildingVehicle(player)
	if not vehicle or typeof(targets) ~= "table" or throttled(player) then
		return
	end
	-- no vehicle has more parts than this, so anything past it isn't a real selection
	local list = {}
	for index = 1, Config.Build.MaxPartsPerVehicle + 1 do
		if targets[index] == nil then
			break
		end
		table.insert(list, targets[index])
	end
	removeParts(player, vehicle, list, mirror)
end

-- Resize / rotate / scale a block, or move any placed part. `mirror` is false or a plane (see Mirror):
-- the same edit is copied to the part's twins. Arguments after it depend on `kind`:
--   resize: axis, sign (which face: 1 or -1), extent (the size that face is dragged to)
--   rotate: axis, degrees (any placed part)
--   scale:  factor (2 or 0.5)
--   move:   axis, sign (+1 or -1): one grid cell; the part carries whatever hangs off it
--   dragto: axis, target (centre position along that axis, in the core's space)
--   move and dragto take a list of further selected parts as `c`
-- `snapArg` (last) is the grid in use, as for placing: a size (or 0 = free) and where it starts.
-- Mirrors a selection's move: the twins of everything selected shift by the same distance, reflected.
-- Twins that are themselves selected have already moved. Returns why one of them couldn't, if so.
local function shiftTwins(
	vehicle: Model,
	part: BasePart,
	others: { BasePart },
	plane: any,
	axis: string,
	distance: number
): string?
	if math.abs(distance) < 1e-3 then
		return nil
	end
	local selection = table.clone(others)
	table.insert(selection, part)
	local taken = {}
	for _, member in selection do
		taken[member] = true
	end
	-- one batch per direction: along the axis as it is, or reversed
	local same, reversed = {}, {}
	for _, member in selection do
		for _, twin in Mirror.twins(vehicle, member, plane, false) do
			if not taken[twin.part] then
				taken[twin.part] = true
				table.insert(if twin.axes[axis] then reversed else same, twin.part)
			end
		end
	end
	local failure
	for sign, batch in { [1] = same, [-1] = reversed } do
		local first = table.remove(batch)
		if first then
			local ok, reason = BlockEditor.shift(vehicle, first, axis, sign * distance, batch)
			if not ok then
				failure = reason or "can't move"
			end
		end
	end
	return failure
end

local function onEditBlock(player: Player, kind: any, target: any, mirror: any, a: any, b: any, c: any, snapArg: any)
	local vehicle = buildingVehicle(player)
	if not vehicle or editThrottled(player) then
		return
	end
	local snap = Grid.sanitize(snapArg)
	local part = ownPart(vehicle, target)
	if part and part:GetAttribute("Kind") == "hingehead" then
		part = Hinges.baseOf(part) -- moving a head means moving its hinge (and the arm goes along)
	end
	if not part then
		return
	end

	-- move / dragto can bring a selection along: `c` lists the other selected parts
	local others: { BasePart } = {}
	if (kind == "move" or kind == "dragto") and type(c) == "table" then
		local seen = { [part] = true }
		for index = 1, math.min(#c, MAX_SELECTION) do
			local other = ownPart(vehicle, c[index])
			if other and other:GetAttribute("Kind") == "hingehead" then
				other = Hinges.baseOf(other)
			end
			if other and not seen[other] and (other:GetAttribute("Uid") or 0) > 1 then
				seen[other] = true
				table.insert(others, other)
			end
		end
	end

	-- `flips` is nil for the part itself. For a mirror twin it holds the axes the twin is reflected
	-- across, and a direction along one of them is reversed
	local edit: (BasePart, Mirror.Axes?) -> (boolean, string?)
	if kind == "move" then
		if not isAxis(a) or (b ~= 1 and b ~= -1) or (part:GetAttribute("Uid") or 0) <= 1 then
			return
		end
		edit = function(block, flips)
			return BlockEditor.move(vehicle, block, a, if flips and flips[a] then -b else b, 1, snap, others)
		end
	elseif kind == "dragto" then
		if not isAxis(a) or not isFiniteNumber(b) or (part:GetAttribute("Uid") or 0) <= 1 then
			return
		end
		edit = function(block, flips)
			return BlockEditor.moveTo(vehicle, block, a, if flips and flips[a] then -b else b, snap, others)
		end
	elseif kind == "resize" then
		if not isAxis(a) or (b ~= 1 and b ~= -1) or not isFiniteNumber(c) then
			return
		end
		edit = function(block, flips)
			return BlockEditor.resize(vehicle, block, a, if flips and flips[a] then -b else b, c, snap)
		end
	elseif kind == "rotate" then
		local unit = Config.Build.AngleSteps[1]
		if not isAxis(a) or not isFiniteNumber(b) or math.abs(b) > 360 or b % unit ~= 0 or b == 0 then
			return
		end
		if (part:GetAttribute("Uid") or 0) <= 1 then
			return
		end
		edit = function(block, flips)
			-- a mirror image turns the other way about every axis except the one it is reflected along
			local degrees = b
			for flipped in flips or {} do
				if flipped ~= a then
					degrees = -degrees
				end
			end
			return BlockEditor.rotate(vehicle, block, a, degrees, snap)
		end
	elseif kind == "scale" then
		if a ~= 2 and a ~= 0.5 then
			return
		end
		edit = function(block)
			return BlockEditor.scale(vehicle, block, a, snap)
		end
	else
		return
	end

	local item = Catalog.Items[part:GetAttribute("ItemId")]
	local stretches = kind == "resize" and item ~= nil and item.Stretch ~= nil
	if (kind == "resize" or kind == "scale") and part:GetAttribute("Kind") ~= "block" and not stretches then
		notify(player, "Only blocks can be resized or scaled")
		return
	end

	if not inReach(player, part.Position) then
		notify(player, "Too far away")
		return
	end

	if #others > 0 then
		local before = Grid.measure(vehicle.PrimaryPart.CFrame, part)
		local ok, reason = edit(part, nil)
		if not ok then
			notify(player, reason or "Can't edit that")
			return
		end
		local moved = Grid.measure(vehicle.PrimaryPart.CFrame, part)[a] - before[a]
		local twinReason = shiftTwins(vehicle, part, others, Mirror.normalize(mirror), a, moved)
		if twinReason then
			notify(player, "Mirror: " .. twinReason)
		end
		return
	end

	local twins = Mirror.twins(vehicle, part, Mirror.normalize(mirror), false)
	local ok, reason = edit(part, nil)
	if not ok then
		notify(player, reason or "Can't edit that")
		return
	end
	for _, twin in twins do
		local twinOk, twinReason = edit(twin.part, twin.axes)
		if not twinOk then
			notify(player, "Mirror: " .. (twinReason or "can't edit"))
		end
	end
end

local function onSetDrivetrain(player: Player, mode: any)
	local vehicle = VehicleService.get(player)
	if vehicle and table.find(Catalog.DrivetrainModes, mode) and not clickThrottled(player, "drivetrain") then
		Drivetrain.setMode(vehicle, mode)
	end
end

local function onToggleFlag(player: Player, target: any, flag: any, mirror: any)
	local vehicle = buildingVehicle(player)
	if not vehicle or (flag ~= "Driven" and flag ~= "Steers") or clickThrottled(player, "flag") then
		return
	end
	local wheel = ownPart(vehicle, target)
	if wheel and wheel:GetAttribute("Kind") == "wheel" then
		local value = not wheel:GetAttribute(flag)
		wheel:SetAttribute(flag, value)
		-- set by hand: Drivetrain.refresh leaves this wheel's flags alone from now on
		wheel:SetAttribute("Manual", true)

		-- the wheels that mirror it get the same setting, so a pair never ends up lopsided
		for _, twin in Mirror.twins(vehicle, wheel, Mirror.normalize(mirror), true) do
			twin.part:SetAttribute(flag, value)
			twin.part:SetAttribute("Manual", true)
		end
	end
end

-- Changes what one block or shape is made of and what colour it is painted. A nil `materialId` leaves
-- its material alone. False for anything else (modules have no material).
local function repaint(vehicle: Model, part: BasePart, materialId: string?, paint: string?): boolean
	-- the core of a vehicle has no ItemId: its type is on the model
	local def = if part:GetAttribute("Kind") == "body"
		then Catalog.bodyDef(vehicle:GetAttribute("BodyId"))
		else Catalog.Items[part:GetAttribute("ItemId")]
	if not def or (def.Module ~= "block" and def.Module ~= "shape") then
		return false
	end

	local old = Materials.Items[Materials.sanitize(part:GetAttribute("MaterialId"))]
	local nextId = materialId or Materials.sanitize(part:GetAttribute("MaterialId"))
	part:SetAttribute("Paint", paint)
	Materials.apply(part, def, nextId)

	-- health follows the new toughness, so a damaged part stays just as damaged
	local ratio = Materials.Items[nextId].Toughness / old.Toughness
	local health, max = part:GetAttribute("Health"), part:GetAttribute("MaxHealth")
	if health and max then
		part:SetAttribute("MaxHealth", max * ratio)
		part:SetAttribute("Health", health * ratio)
	end
	return true
end

local function onSetMaterial(player: Player, list: any, materialArg: any, mirror: any, paintArg: any)
	local vehicle = buildingVehicle(player)
	if not vehicle or typeof(list) ~= "table" or clickThrottled(player, "paint") then
		return
	end
	-- "keep" paints the colour only
	local materialId = if materialArg == "keep" then nil else Materials.sanitize(materialArg)
	local paint = Materials.sanitizePaint(paintArg)
	local painted: Vector3? = nil
	local done: { [BasePart]: boolean } = {} -- repeats and twins are only painted once
	for index = 1, math.min(#list, 1000) do
		local part = ownPart(vehicle, list[index])
		if part and not done[part] and repaint(vehicle, part, materialId, paint) then
			done[part] = true
			painted = painted or part.Position
			for _, twin in Mirror.twins(vehicle, part, Mirror.normalize(mirror), true) do
				if not done[twin.part] then
					done[twin.part] = true
					repaint(vehicle, twin.part, materialId, paint)
				end
			end
		end
	end
	if painted then
		Sounds.play("Paint", painted)
	end
end

-- The joints that are driven by a key pair, and so belong to a group
local CHANNEL_KINDS = { hinge = true, motor = true, piston = true, ram = true }

-- Puts a hinge, motor or piston (or its head) on a group, and its mirror twins with it
local function onSetChannel(player: Player, target: any, channel: any, mirror: any)
	local vehicle = buildingVehicle(player)
	if
		not vehicle
		or typeof(channel) ~= "number"
		or channel ~= math.floor(channel)
		or channel < 1
		or channel > Config.Channels.Count
		or clickThrottled(player, "channel")
	then
		return
	end
	local joint = ownPart(vehicle, target)
	if joint and joint:GetAttribute("Kind") == "hingehead" then
		joint = Hinges.baseOf(joint)
	end
	if not joint or not CHANNEL_KINDS[joint:GetAttribute("Kind")] then
		return
	end
	joint:SetAttribute("Channel", channel)
	for _, twin in Mirror.twins(vehicle, joint, Mirror.normalize(mirror), true) do
		if CHANNEL_KINDS[twin.part:GetAttribute("Kind")] then
			twin.part:SetAttribute("Channel", channel)
		end
	end
end

-- The part a settings request is about: a placed part of the sender's own vehicle, in reach. A joint's
-- head stands for its base, which is where the settings live.
local function settingsTarget(player: Player, vehicle: Model, value: any): BasePart?
	local part = ownPart(vehicle, value)
	if part and part:GetAttribute("Kind") == "hingehead" then
		part = Hinges.baseOf(part)
	end
	if not part then
		return nil
	end
	if not inReach(player, part.Position) then
		notify(player, "Too far away")
		return nil
	end
	return part
end

local MAX_SELECTION = 1000

-- The parts a request is about (a list, so a whole selection counts as one edit)
local function settingsTargets(player: Player, vehicle: Model, list: any): { { part: BasePart, index: number } }
	local targets = {}
	if typeof(list) ~= "table" then
		return targets
	end
	for index = 1, math.min(#list, MAX_SELECTION) do
		local part = settingsTarget(player, vehicle, list[index])
		if part then
			table.insert(targets, { part = part, index = index })
		end
	end
	return targets
end

-- Changes one setting on the given parts and their mirror twins. `value` is one value for all of them,
-- or a list with one for each. A part without that setting is left alone.
local function onSetProperty(player: Player, list: any, name: any, value: any, mirror: any)
	local vehicle = buildingVehicle(player)
	if not vehicle or editThrottled(player) then
		return
	end
	if name == "Payload" then
		local allowed, reason = Loader.check(player, value)
		if not allowed then
			notify(player, reason or "Can't load that")
			return
		end
	end
	local failed
	for _, target in settingsTargets(player, vehicle, list) do
		local own = value
		if typeof(value) == "table" then
			own = value[target.index]
		end
		local ok, reason = PropertyEditor.set(vehicle, target.part, name, own, Mirror.normalize(mirror))
		if not ok then
			failed = reason or "Can't change that"
		end
	end
	if failed then
		notify(player, failed)
	end
end

-- Puts every setting of the parts (and their mirror twins) back to what the Catalog says
local function onResetProperties(player: Player, list: any, mirror: any)
	local vehicle = buildingVehicle(player)
	if not vehicle or editThrottled(player) then
		return
	end
	for _, target in settingsTargets(player, vehicle, list) do
		PropertyEditor.reset(vehicle, target.part, Mirror.normalize(mirror))
	end
end

-- Stores a Computer module's program. The server never runs it: the driver's client does (client/Computer).
local function onSetProgram(player: Player, target: any, source: any)
	local vehicle = buildingVehicle(player)
	if not vehicle or typeof(source) ~= "string" or #source > Config.Computer.MaxSource or not utf8.len(source) then
		return
	end
	if editThrottled(player) then
		notify(player, "Not saved, try again")
		return
	end
	local part = settingsTarget(player, vehicle, target)
	if not part or part:GetAttribute("Kind") ~= "computer" then
		return
	end
	part:SetAttribute("Code", source)
	notify(player, "Program saved")
end

local function onSetBuilding(player: Player, building: any)
	local vehicle = VehicleService.get(player)
	if vehicle and typeof(building) == "boolean" then
		if building and not Zones.holds(vehicle) then
			notify(player, "Drive it fully inside your build zone to build on it")
			return
		end
		VehicleService.setBuilding(vehicle, building)
		if not building and not Structure.isVehicle(vehicle) then
			notify(player, "Add a Driver Seat or RC Receiver to make this a vehicle")
		end
	end
end

local function isPlacement(value: any): boolean
	return typeof(value) == "table"
		and isFiniteVector(value.ground)
		and isFiniteVector(value.forward)
		and value.forward.Magnitude < 2 -- a direction, not an infinity
		and isFiniteNumber(value.lift)
end

local function onTransform(player: Player, kind: any, value: any)
	if kind == "rotate" or kind == "lift" then
		if typeof(value) == "number" and value == value and not transformThrottled(player, kind) then
			VehicleService.transform(player, kind, value)
		end
	elseif kind == "place" and isPlacement(value) then
		local vehicle = VehicleService.get(player)
		if not vehicle or value.vehicle ~= vehicle then
			return
		end
		if not transformThrottled(player, kind) then
			VehicleService.transform(player, kind, value)
		end
		-- always answer, even if nothing moved: the client is showing its own preview
		Remotes.TransformResult:FireClient(player, vehicle, vehicle:GetPivot())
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
	Remotes.PlaceLink.OnServerEvent:Connect(onPlaceLink)
	Remotes.StartBuild.OnServerEvent:Connect(onStartBuild)
	Remotes.Remove.OnServerEvent:Connect(onRemove)
	Remotes.RemoveMany.OnServerEvent:Connect(onRemoveMany)
	Remotes.EditBlock.OnServerEvent:Connect(onEditBlock)
	Remotes.SetDrivetrain.OnServerEvent:Connect(onSetDrivetrain)
	Remotes.ToggleFlag.OnServerEvent:Connect(onToggleFlag)
	Remotes.SetMaterial.OnServerEvent:Connect(onSetMaterial)
	Remotes.SetChannel.OnServerEvent:Connect(onSetChannel)
	Remotes.SetProperty.OnServerEvent:Connect(onSetProperty)
	Remotes.ResetProperties.OnServerEvent:Connect(onResetProperties)
	Remotes.SetProgram.OnServerEvent:Connect(onSetProgram)
	Remotes.SetBuilding.OnServerEvent:Connect(onSetBuilding)
	Remotes.TransformVehicle.OnServerEvent:Connect(onTransform)
	Remotes.EnterVehicle.OnServerEvent:Connect(onEnter)
	Remotes.ResetVehicle.OnServerEvent:Connect(VehicleService.reset)
	Remotes.DestroyVehicle.OnServerEvent:Connect(VehicleService.destroy)

	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastAction[player] = nil
		lastEdit[player] = nil
		lastTransform[player] = nil
	end)
end

return BuildService