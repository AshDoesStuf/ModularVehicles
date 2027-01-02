--[[
	Destructibles
	Any Model or Part tagged `Destructible` in Studio shatters when a vehicle rams it or a cannon /
	warhead blast wears its Health down, and comes back later.

	Optional attributes on the tagged object:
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

type State = { template: Instance, health: number }
local states: { [Instance]: State } = {}
local pieceCount = 0
local random = Random.new()

local folder = Instance.new("Folder")
folder.Name = "DestructiblePieces"
folder.Parent = workspace

local function setting(object: Instance, name: string): number
	local value = object:GetAttribute(name)
	return if typeof(value) == "number" then value else (cfg :: any)[name]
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

-- Is a vehicle sitting where the object would reappear?
local function blocked(parts: { BasePart }): boolean
	for _, part in parts do
		for _, other in workspace:GetPartBoundsInBox(part.CFrame, part.Size) do
			local model = other:FindFirstAncestorOfClass("Model")
			if model and CollectionService:HasTag(model, Config.Tags.Vehicle) then
				return true
			end
		end
	end
	return false
end

local function respawn(template: Instance, parent: Instance)
	if not parent:IsDescendantOf(game) then
		return
	end
	if blocked(partsOf(template)) then
		task.delay(cfg.RetryDelay, respawn, template, parent)
		return
	end
	template.Parent = parent -- still tagged, so it is picked up again
end

function Destructibles.smash(object: Instance, push: Vector3)
	local state = states[object]
	local parent = object.Parent
	if not state or not parent or not object:IsDescendantOf(workspace) then
		return
	end
	states[object] = nil
	local delay = setting(object, "RespawnTime")
	local parts = partsOf(object)
	local budget = math.max(1, math.floor(cfg.PiecesPerObject / math.max(#parts, 1)))
	local position = nil
	for _, part in parts do
		if part.Transparency < 1 then
			position = position or part.Position
			shatter(part, push, budget)
		end
	end
	object:Destroy()
	if position then
		Sounds.play("Crash", position, 0.7)
	end
	if delay > 0 then
		task.delay(delay, respawn, state.template, parent)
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
	local broken = {}
	for object, state in states do
		if not object:IsDescendantOf(workspace) then
			continue
		end
		local nearest = math.huge
		for _, part in partsOf(object) do
			nearest = math.min(nearest, distanceTo(part, position))
		end
		if nearest > radius then
			continue
		end
		state.health -= damage * (1 - nearest / radius / 2)
		if state.health <= 0 then
			table.insert(broken, object)
		end
	end
	for _, object in broken do
		local part = partsOf(object)[1]
		local away = if part then part.Position - position else Vector3.yAxis
		Destructibles.smash(object, (away + Vector3.yAxis).Unit * cfg.BlastPush)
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

	local targets = {}
	for object in states do
		if speed >= setting(object, "RamSpeed") and object:IsDescendantOf(workspace) then
			table.insert(targets, object)
		end
	end
	if #targets == 0 then
		return
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = targets

	local owner = Players:GetPlayerByUserId(vehicle:GetAttribute("OwnerId") or 0)
	local ahead = cfg.LookAhead + (if owner then owner:GetNetworkPing() * 2 else 0)
	local move = velocity * math.min(ahead, cfg.MaxLookAhead)
	local box, size = vehicle:GetBoundingBox()
	local steps = math.clamp(math.ceil(move.Magnitude / math.max(math.min(size.X, size.Z), 2)), 1, 8)

	for step = 0, steps do
		for _, part in workspace:GetPartBoundsInBox(box + move * (step / steps), size, params) do
			local object: Instance? = part
			while object and not states[object] do
				object = object.Parent
			end
			if object then
				Destructibles.smash(object, velocity * cfg.RamCarry + Vector3.yAxis * cfg.Scatter)
			end
		end
	end
end

local function register(object: Instance)
	if object:IsDescendantOf(folder) then
		return
	end
	states[object] = { template = object:Clone(), health = setting(object, "Health") }
end

function Destructibles.init()
	for _, object in CollectionService:GetTagged(tag) do
		register(object)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(register)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(object)
		states[object] = nil
	end)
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
