--[[
	Destructibles
	Any Model or Part tagged `Destructible` in Studio can be smashed by ramming it or by cannon /
	warhead blasts. In a Model every part breaks on its own, so a hit only takes out what it reaches.
	A broken part is only hidden (its welds switched off), and comes back later.

	Optional attributes, on a part or on any model above it (the nearest one wins):
	  Health       blast damage it takes before breaking
	  RamSpeed     studs/s a vehicle has to be doing to smash it
	  RespawnTime  seconds until it comes back; 0 or less = never

	Ramming looks ahead of the vehicle instead of waiting for a touch: the driver's client does the
	physics, so by the time the server saw a touch the vehicle would already have bounced off.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local Sounds = require(script.Parent.Sounds)

local Destructibles = {}

local cfg = Config.Destructibles
local tag = Config.Tags.Destructible

type State = { root: Instance, health: number, cframe: CFrame }
local states: { [BasePart]: State } = {} -- one per breakable part; taken out while it is broken
local broken: { [BasePart]: boolean } = {}
local lastSound = 0
local pieceCount = 0
local random = Random.new()

local folder = Instance.new("Folder")
folder.Name = "DestructiblePieces"
folder.Parent = workspace

local function log(...)
	if cfg.Debug then
		print("[Destructibles]", ...)
	end
end

local function setting(part: BasePart, name: string): number
	local object: Instance? = part
	while object and object ~= workspace do
		local value = object:GetAttribute(name)
		if typeof(value) == "number" then
			return value
		end
		object = object.Parent
	end
	return (cfg :: any)[name]
end

local function partsOf(object: Instance): { BasePart }
	local parts = {}
	if object:IsA("BasePart") then
		table.insert(parts, object)
	end
	for _, child in object:GetDescendants() do
		if child:IsA("BasePart") then
			table.insert(parts, child)
		end
	end
	return parts
end

-- Cuts a part's box into smaller blocks that fly off
local function shatter(part: BasePart, push: Vector3, budget: number)
	local size = part.Size
	local function cuts(length: number): number
		return math.clamp(math.floor(length / cfg.PieceSize + 0.5), 1, cfg.MaxCuts)
	end
	local nx, ny, nz = cuts(size.X), cuts(size.Y), cuts(size.Z)
	local cell = Vector3.new(size.X / nx, size.Y / ny, size.Z / nz)
	local made = 0
	for x = 1, nx do
		for y = 1, ny do
			for z = 1, nz do
				if made >= budget or pieceCount >= cfg.MaxPieces then
					return
				end
				made += 1
				pieceCount += 1
				local offset = Vector3.new(x - 0.5, y - 0.5, z - 0.5) * cell - size / 2
				local piece = Instance.new("Part")
				piece.Size = cell
				piece.CFrame = part.CFrame * CFrame.new(offset)
				piece.Color = part.Color
				piece.Material = part.Material
				piece.Transparency = part.Transparency
				piece.CollisionGroup = Config.Collision.Debris
				piece.CanTouch = false -- so crash damage never counts a piece as a wall
				piece.CustomPhysicalProperties = PhysicalProperties.new(cfg.PieceDensity, 0.5, 0.2)
				piece.AssemblyLinearVelocity = push + random:NextUnitVector() * cfg.Scatter
				piece.AssemblyAngularVelocity = random:NextUnitVector() * 6
				piece.Destroying:Once(function()
					pieceCount -= 1
				end)
				piece.Parent = folder
				pcall(piece.SetNetworkOwner, piece, nil)
				Debris:AddItem(piece, cfg.PieceLifetime)
			end
		end
	end
end

-- Is a vehicle sitting where the part would reappear?
local function blocked(part: BasePart, cframe: CFrame): boolean
	for _, other in workspace:GetPartBoundsInBox(cframe, part.Size) do
		local model = other:FindFirstAncestorOfClass("Model")
		if model and CollectionService:HasTag(model, Config.Tags.Vehicle) then
			return true
		end
	end
	return false
end

-- Makes a part vanish without removing it. Returns what puts it back.
local function hide(part: BasePart): () -> ()
	local undo: { () -> () } = {}
	local function set(object: any, property: string, value: any)
		local old = object[property]
		object[property] = value
		table.insert(undo, function()
			object[property] = old
		end)
	end
	-- welds first, so anchoring this part doesn't freeze everything joined to it
	for _, joint in part:GetJoints() do
		if joint:IsA("WeldConstraint") or joint:IsA("JointInstance") then
			set(joint, "Enabled", false)
		end
	end
	set(part, "Anchored", true)
	set(part, "CanCollide", false)
	set(part, "CanQuery", false)
	set(part, "CanTouch", false)
	set(part, "Transparency", 1)
	for _, child in part:GetDescendants() do
		if child:IsA("Decal") then -- textures too
			set(child, "Transparency", 1)
		elseif
			child:IsA("LayerCollector")
			or child:IsA("Light")
			or child:IsA("ParticleEmitter")
			or child:IsA("Fire")
			or child:IsA("Smoke")
			or child:IsA("ProximityPrompt")
		then
			set(child, "Enabled", false)
		end
	end
	return function()
		-- backwards, so the welds come on again after the part is back in place
		for index = #undo, 1, -1 do
			undo[index]()
		end
	end
end

local add: (part: BasePart, root: Instance) -> ()

local function respawn(part: BasePart, state: State, restore: () -> ())
	if not broken[part] or not part.Parent then
		return
	end
	if blocked(part, state.cframe) then
		task.delay(cfg.RetryDelay, respawn, part, state, restore)
		return
	end
	part.CFrame = state.cframe
	restore()
	broken[part] = nil
	add(part, state.root)
end

function Destructibles.smash(part: BasePart, push: Vector3)
	local state = states[part]
	if not state or not part:IsDescendantOf(workspace) then
		return
	end
	states[part] = nil
	broken[part] = true
	local delay = setting(part, "RespawnTime")
	shatter(part, push, cfg.PiecesPerPart)
	if os.clock() - lastSound > 0.15 then -- one crash, however many parts go at once
		lastSound = os.clock()
		Sounds.play("Crash", part.Position, 0.7)
	end
	local restore = hide(part)
	if delay > 0 then
		task.delay(delay, respawn, part, state, restore)
	end
end

-- Distance from a point to the nearest point of a part's box
local function distanceTo(part: BasePart, point: Vector3): number
	local to = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	local nearest = Vector3.new(
		math.clamp(to.X, -half.X, half.X),
		math.clamp(to.Y, -half.Y, half.Y),
		math.clamp(to.Z, -half.Z, half.Z)
	)
	return (to - nearest).Magnitude
end

-- A cannon shell or warhead going off
function Destructibles.blast(position: Vector3, radius: number, damage: number)
	local destroyed = {}
	local touched = workspace:GetPartBoundsInRadius(position, radius)
	local breakable, toughest = 0, 0
	for _, part in touched do
		local state = states[part]
		if not state then
			continue
		end
		local nearest = math.min(distanceTo(part, position), radius)
		state.health -= damage * (1 - nearest / radius / 2)
		breakable += 1
		toughest = math.max(toughest, state.health)
		if state.health <= 0 then
			table.insert(destroyed, part)
		end
	end
	log(`blast reached {#touched} parts, {breakable} breakable, {#destroyed} broke, most health left {math.round(toughest)}`)
	for _, part in destroyed do
		local away = part.Position - position
		Destructibles.smash(part, (away + Vector3.yAxis).Unit * cfg.BlastPush)
	end
end

local function ram(vehicle: Model)
	local body = vehicle.PrimaryPart
	if not body or vehicle:GetAttribute("Building") ~= false then
		return
	end
	local velocity = body.AssemblyLinearVelocity
	local speed = velocity.Magnitude
	if speed < cfg.MinRamSpeed then
		return
	end
	-- a launched warhead has to touch its target to go off, so don't clear the way for it
	if vehicle:GetAttribute("HomeId") then
		for _, child in vehicle:GetChildren() do
			if child:GetAttribute("Kind") == "warhead" then
				return
			end
		end
	end

	local owner = Players:GetPlayerByUserId(vehicle:GetAttribute("OwnerId") or 0)
	local ahead = cfg.LookAhead + (if owner then owner:GetNetworkPing() * 2 else 0)
	local move = velocity * math.min(ahead, cfg.MaxLookAhead)
	local box, size = vehicle:GetBoundingBox()
	local steps = math.clamp(math.ceil(move.Magnitude / math.max(math.min(size.X, size.Z), 2)), 1, 8)

	for step = 0, steps do
		for _, part in workspace:GetPartBoundsInBox(box + move * (step / steps), size) do
			if states[part] and speed >= setting(part, "RamSpeed") then
				Destructibles.smash(part, velocity * cfg.RamCarry + Vector3.yAxis * cfg.Scatter)
			end
		end
	end
end

function add(part: BasePart, root: Instance)
	if states[part] or broken[part] or part:IsA("Terrain") or part.Transparency >= 1 then
		return
	end
	states[part] = { root = root, health = setting(part, "Health"), cframe = part.CFrame }
end

local watching: { [Instance]: RBXScriptConnection } = {}

local function register(object: Instance)
	for _, part in partsOf(object) do
		add(part, object)
	end
	watching[object] = object.DescendantAdded:Connect(function(child)
		if child:IsA("BasePart") then
			add(child, object)
		end
	end)
end

local function unregister(object: Instance)
	if watching[object] then
		watching[object]:Disconnect()
		watching[object] = nil
	end
	for part, state in states do
		if state.root == object then
			states[part] = nil
		end
	end
end

function Destructibles.init()
	for _, object in CollectionService:GetTagged(tag) do
		register(object)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(register)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(unregister)
	local count = 0
	for _ in states do
		count += 1
	end
	log(`{#CollectionService:GetTagged(tag)} tagged objects, {count} breakable parts`)
	RunService.Heartbeat:Connect(function()
		if next(states) == nil then
			return
		end
		for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
			ram(vehicle)
		end
	end)
end

return Destructibles
