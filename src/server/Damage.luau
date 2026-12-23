--[[
	Damage
	Crash damage and snapping welds, for vehicles that are out of build mode.

	How a crash is found: the driver's client simulates the vehicle, and the server only sees its
	speed (about 20 times a second). Every Config.Damage.SampleInterval the speed is compared with the
	last check. Gravity is taken out of the comparison (a steady fall or resting on the ground changes
	nothing), so what is left is a sudden push from something solid: a wall, a landing, another vehicle.
	A push bigger than Config.Damage.Trigger starts an "event", and the checks that follow keep adding to
	it until the speed settles, so a crash that is spread over a few checks counts as one hit.

	Where it hit: every part listens to Touched and remembers what it last touched, and from which
	side. When an event ends, only parts that touched something shortly before it, on the side the
	push came from, take damage. (Wheels sitting on the ground don't pay for a head-on crash.)

	What a hit does to a part:
	  - Health goes down. At 0 the part is destroyed; whatever was only attached through it breaks off.
	  - A hit bigger than the part's weld strength snaps all of its welds: it, and whatever was only
	    attached through it, becomes debris.
	The core and the driver's seat never take damage.

	Debris is ordinary unanchored parts in workspace.VehicleDebris. They stay until the world holds more
	than Config.Damage.DebrisLimit, then the oldest go first. Debris never collides with other debris
	(see Main.server), which keeps big piles cheap, but it does hit vehicles and the world.

	Damage.breakOff is the same thing a crash does, so something else (a release button, a bolt module)
	can use it to throw a part off a vehicle on purpose.

	Showing it and repairing it: the client draws damage from the parts' Health / MaxHealth attributes (see
	client/DamageVisuals). When a vehicle leaves build mode its IntegrityMax attribute is set to all the parts'
	MaxHealth added up, which is what the driver's Integrity bar counts the surviving health against. When it
	goes back into build mode every damaged part is restored (Damage.repair, Config.Damage.RepairInBuild); parts
	that were destroyed or came off are gone for good and have to be placed again.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Drivetrain = require(Shared.Drivetrain)
local Materials = require(Shared.Materials)
local Remotes = require(Shared.Remotes)
local Catalog = require(Shared.Catalog)

local Assembly = require(script.Parent.Assembly)
local Hinges = require(script.Parent.Hinges)
local PvP = require(script.Parent.PvP)
local Sounds = require(script.Parent.Sounds)

local Damage = {}

local cfg = Config.Damage

type Contact = { dir: Vector3?, time: number }

type Event = {
	start: number,
	total: number, -- all the speed changes of the event added together
	push: Vector3, -- the speed changes as a direction (which way the vehicle was thrown)
}

type State = {
	lastVelocity: Vector3,
	event: Event?,
	contacts: { [BasePart]: Contact },
	connections: { RBXScriptConnection },
	quietUntil: number,
	blockedAt: number?, -- last touched by someone who isn't allowed to hurt this vehicle
}

local states: { [Model]: State } = {}
local debrisParts: { BasePart } = {} -- oldest first

local debrisFolder = Instance.new("Folder")
debrisFolder.Name = "VehicleDebris"
debrisFolder.Parent = workspace

local function log(...)
	if cfg.Debug then
		print("[Damage]", ...)
	end
end

----------------------------------------------------------------------------------------------------
-- Health
----------------------------------------------------------------------------------------------------

-- Parts that can be hurt: everything placed on the vehicle except the core and the driver's seat
local function isDamageable(part: Instance): boolean
	if not part:IsA("BasePart") or part:GetAttribute("Uid") == nil then
		return false
	end
	local kind = part:GetAttribute("Kind")
	-- a free build's heart is what its origin hangs from (see Structure): it is as tough as a core
	return kind ~= nil and kind ~= "body" and kind ~= "seat" and not part:GetAttribute("Heart")
end

local function materialToughness(part: BasePart): number
	local item = Catalog.Items[part:GetAttribute("ItemId")] -- a truss is weaker than solid material
	local toughness = Materials.Items[Materials.sanitize(part:GetAttribute("MaterialId"))].Toughness
	return toughness * (item and item.Toughness or 1)
end

local function maxHealthOf(part: BasePart): number
	local size = part.Size
	local base = math.clamp(size.X * size.Y * size.Z * cfg.HealthPerVolume, cfg.MinHealth, cfg.MaxHealth)
	return base * (cfg.Toughness[part:GetAttribute("Kind")] or 1) * materialToughness(part)
end

-- Called when the vehicle leaves build mode. MaxHealth is worked out again (a block may have been
-- resized); damage a part already has is kept.
local function prepare(part: BasePart)
	local max = maxHealthOf(part)
	part:SetAttribute("MaxHealth", max)
	part:SetAttribute("Health", math.min(part:GetAttribute("Health") or max, max))
end

----------------------------------------------------------------------------------------------------
-- Debris
----------------------------------------------------------------------------------------------------

local function makeDebris(part: BasePart)
	CollectionService:RemoveTag(part, Config.Tags.Module)
	part:SetAttribute("Uid", nil)
	part:SetAttribute("Debris", true)
	part.CollisionGroup = Config.Collision.Debris

	-- nobody is driving it any more: the forces the client was writing every frame would stay on
	-- at their last value, and motors would keep spinning
	for _, child in part:GetChildren() do
		if child:IsA("VectorForce") then
			child:Destroy()
		end
	end
	local forceAttachment = part:FindFirstChild("ForceAttachment")
	if forceAttachment then
		forceAttachment:Destroy()
	end
	local joint = part:FindFirstChild("Joint")
	if joint then
		-- the property names differ between joint types, so each is tried on its own
		pcall(function()
			(joint :: any).ActuatorType = Enum.ActuatorType.None
		end)
		pcall(function()
			(joint :: any).AngularActuatorType = Enum.ActuatorType.None
		end)
	end

	part.Parent = debrisFolder
end

local function trackDebris(parts: { BasePart })
	for _, part in parts do
		table.insert(debrisParts, part)
	end
	if #debrisParts <= cfg.DebrisLimit then
		return
	end
	-- parts that were destroyed some other way (fell out of the world) don't count
	local alive = {}
	for _, part in debrisParts do
		if part.Parent then
			table.insert(alive, part)
		end
	end
	debrisParts = alive
	while #debrisParts > cfg.DebrisLimit do
		table.remove(debrisParts, 1):Destroy()
	end
end

-- Parts that came loose leave the vehicle. A tow hitch is destroyed instead: a coupling is torn down
-- when its hitch is (see HitchLinks), which a hitch that merely moved out of the vehicle would not do.
local function release(vehicle: Model, loose: { BasePart })
	local debris = {}
	for _, part in loose do
		if part:GetAttribute("Kind") == "hitch" then
			part:Destroy()
		else
			part:SetAttribute("OwnerId", vehicle:GetAttribute("OwnerId"))
			makeDebris(part)
			table.insert(debris, part)
		end
	end
	trackDebris(debris)
	Drivetrain.refresh(vehicle)
end

----------------------------------------------------------------------------------------------------
-- Hurting parts
----------------------------------------------------------------------------------------------------

local function weldStrengthOf(part: BasePart): number
	return cfg.WeldStrength * (cfg.Toughness[part:GetAttribute("Kind")] or 1) * materialToughness(part)
end

-- Snaps every weld of a part, whatever its health. It and whatever it was holding up become debris.
-- Returns how many parts came off.
function Damage.breakOff(vehicle: Model, part: BasePart): number
	if not isDamageable(part) or part.Parent ~= vehicle then
		return 0
	end
	local loose = Assembly.snap(vehicle, part)
	release(vehicle, loose)
	return #loose
end

-- Throws these parts off the vehicle as debris. The caller has already cut the welds holding them on.
function Damage.detach(vehicle: Model, parts: { BasePart })
	release(vehicle, parts)
end

-- Puts every damaged part of the vehicle back to full health and returns how many were repaired. Parts that
-- were destroyed or came off are not brought back.
function Damage.repair(vehicle: Model): number
	local repaired = 0
	for _, child in vehicle:GetChildren() do
		if isDamageable(child) then
			local health, max = child:GetAttribute("Health"), child:GetAttribute("MaxHealth")
			if typeof(health) == "number" and typeof(max) == "number" and health < max then
				child:SetAttribute("Health", max)
				repaired += 1
			end
		end
	end
	if repaired > 0 then
		log(`repaired {repaired} parts`)
	end
	return repaired
end

-- damage done since the clients were last told, per vehicle
local unreported: { [Model]: number } = {}

-- One message per hit, however many parts it hurt
local function report(vehicle: Model, amount: number)
	if unreported[vehicle] then
		unreported[vehicle] += amount
		return
	end
	unreported[vehicle] = amount
	task.defer(function()
		local total = unreported[vehicle]
		Remotes.Impact:FireAllClients(vehicle, total)
		local body = vehicle.PrimaryPart
		if body then -- louder for a harder hit
			Sounds.play("Crash", body.Position, math.clamp(total / Config.Feedback.FullImpact, 0.3, 1))
		end
		unreported[vehicle] = nil
	end)
end

-- Gives a part `amount` damage. `amount` is also how hard the part was hit, which decides whether its
-- welds hold.
-- Returns whether it did any.
local function hurt(vehicle: Model, part: BasePart, amount: number): boolean
	-- a joint's moving head is hurt through its base
	if part:GetAttribute("Kind") == "hingehead" then
		part = Hinges.baseOf(part) or part
	end
	if part.Parent ~= vehicle or not isDamageable(part) then
		return false -- already came off in this same hit
	end
	report(vehicle, amount)

	local health = (part:GetAttribute("Health") or maxHealthOf(part)) - amount
	if health <= 0 then
		local loose = Assembly.snap(vehicle, part)
		local index = table.find(loose, part)
		if index then
			table.remove(loose, index)
		end
		part:Destroy() -- wrecked: it leaves nothing behind (a joint's head, and the arm on it, come off as debris)
		release(vehicle, loose)
		log(`{part.Name} destroyed, {#loose} came loose`)
	else
		part:SetAttribute("Health", health)
		if amount > weldStrengthOf(part) then
			local loose = Assembly.snap(vehicle, part)
			release(vehicle, loose)
			log(`{part.Name} snapped off with {#loose - 1} more`)
		end
	end
	return true
end

local function finish(vehicle: Model, state: State, event: Event)
	local strength = event.total - cfg.Trigger
	if strength <= 0 or event.push.Magnitude < 1e-3 then
		return
	end
	if state.blockedAt and state.blockedAt >= event.start - cfg.ContactLead then
		return -- the knock came from someone PvP protects this vehicle from
	end
	local pushDirection = event.push.Unit

	-- who was hit: parts that touched something shortly before, on the side the push came from
	local hit: { BasePart } = {}
	for part, contact in state.contacts do
		if part.Parent ~= vehicle then
			state.contacts[part] = nil
		elseif contact.time >= event.start - cfg.ContactLead then
			if contact.dir == nil or contact.dir:Dot(pushDirection) >= cfg.AlignMin then
				table.insert(hit, part)
			end
		end
	end

	log(`impact {math.round(event.total)}, {#hit} parts hit`)
	if #hit == 0 then
		return -- nothing solid was touched (a rope jerk, a teleport): not a crash
	end

	local amount = strength * cfg.Scale / math.sqrt(#hit)
	for _, part in hit do
		hurt(vehicle, part, amount)
	end
end

----------------------------------------------------------------------------------------------------
-- Watching a vehicle
----------------------------------------------------------------------------------------------------

-- Which way a part was pushed back by what it touched (nil when it can't be told: terrain)
local function outward(part: BasePart, other: BasePart): Vector3?
	if other:IsA("Terrain") then
		return nil
	end
	local ok, point = pcall(function()
		return other:GetClosestPointOnSurface(part.Position)
	end)
	if ok then
		local away = part.Position - point
		if away.Magnitude > 1e-3 then
			return away.Unit
		end
	end
	return nil
end

local function onTouched(vehicle: Model, state: State, part: BasePart, other: BasePart)
	if not other.CanCollide or other:IsDescendantOf(vehicle) then
		return
	end
	if other.Parent and other.Parent:FindFirstChildOfClass("Humanoid") then
		return -- a character (the driver's own, a passenger) is not a wall
	end
	local now = os.clock()
	if not PvP.allows(vehicle, part, other) then
		state.blockedAt = now
		return
	end
	local contact = state.contacts[part]
	if contact and now - contact.time < 0.05 then
		contact.time = now -- the same contact, still going: no need to work the side out again
		return
	end
	state.contacts[part] = { dir = outward(part, other), time = now }
end

-- Direct damage (a Warhead). Ignored for a vehicle that isn't being watched (build mode).
-- Returns whether it did any damage.
function Damage.hit(vehicle: Model, part: BasePart, amount: number): boolean
	return states[vehicle] ~= nil and hurt(vehicle, part, amount)
end

-- A part that was added while the vehicle is out (a Respawner put it back)
function Damage.watchPart(vehicle: Model, part: BasePart)
	local state = states[vehicle]
	if not state then
		return
	end
	if part:GetAttribute("Kind") ~= "hingehead" then
		prepare(part)
	end
	table.insert(state.connections, part.Touched:Connect(function(other)
		onTouched(vehicle, state, part, other)
	end))
end

local function startWatching(vehicle: Model)
	local body = vehicle.PrimaryPart
	if states[vehicle] or not body then
		return
	end
	local state: State = {
		lastVelocity = body.AssemblyLinearVelocity,
		event = nil,
		contacts = {},
		connections = {},
		quietUntil = os.clock() + cfg.StartGrace,
	}
	states[vehicle] = state
	local integrityMax = 0
	for _, child in vehicle:GetChildren() do
		if isDamageable(child) then
			local part = child :: BasePart
			if part:GetAttribute("Kind") ~= "hingehead" then
				prepare(part)
				integrityMax += part:GetAttribute("MaxHealth") or 0
			end
			table.insert(
				state.connections,
				part.Touched:Connect(function(other)
					onTouched(vehicle, state, part, other)
				end)
			)
		end
	end
	vehicle:SetAttribute("IntegrityMax", integrityMax) -- what the driver's Integrity bar counts the surviving health against
end

local function stopWatching(vehicle: Model)
	local state = states[vehicle]
	if state then
		for _, connection in state.connections do
			connection:Disconnect()
		end
		states[vehicle] = nil
	end
end

-- Ignore impacts for a moment: after the vehicle is put somewhere, or has its speed set by hand
function Damage.mute(vehicle: Model, seconds: number)
	local state = states[vehicle]
	if state then
		state.quietUntil = os.clock() + seconds
		state.event = nil
	end
end

local function sample(vehicle: Model, state: State, dt: number)
	local body = vehicle.PrimaryPart
	if not body then
		return
	end
	local now = os.clock()
	local velocity = body.AssemblyLinearVelocity
	local change = velocity - state.lastVelocity
	state.lastVelocity = velocity
	if now < state.quietUntil then
		state.event = nil
		return
	end

	-- A fall changes the speed by gravity * dt, resting on the ground changes it by nothing: take
	-- whichever explanation is closer, so only what neither of them explains is left.
	local gravity = Vector3.new(0, -workspace.Gravity * dt, 0)
	local pushed = change
	if (change - gravity).Magnitude < change.Magnitude then
		pushed = change - gravity
	end
	local size = pushed.Magnitude

	local event = state.event
	if event then
		if size > cfg.Noise then
			event.total += size
			event.push += pushed
		end
		if size <= cfg.Noise or now - event.start > cfg.MaxEventTime then
			state.event = nil
			finish(vehicle, state, event)
		end
	elseif size > cfg.Trigger then
		state.event = { start = now, total = size, push = pushed }
	end
end

local accumulated = 0
local function step(dt: number)
	accumulated += dt
	if accumulated < cfg.SampleInterval then
		return
	end
	local elapsed = accumulated
	accumulated = 0
	for vehicle, state in states do
		sample(vehicle, state, elapsed)
	end
end

local function track(vehicle: Instance)
	if not vehicle:IsA("Model") then
		return
	end
	local function update()
		if vehicle:GetAttribute("Building") ~= false then
			stopWatching(vehicle)
			if cfg.RepairInBuild then
				Damage.repair(vehicle)
			end
		else
			startWatching(vehicle)
		end
	end
	vehicle:GetAttributeChangedSignal("Building"):Connect(update)
	vehicle.Destroying:Connect(function()
		stopWatching(vehicle)
	end)
	update()
end

function Damage.init()
	if not cfg.Enabled then
		return
	end
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		track(vehicle)
	end
	CollectionService:GetInstanceAddedSignal(Config.Tags.Vehicle):Connect(track)
	RunService.Heartbeat:Connect(step)
end

return Damage
