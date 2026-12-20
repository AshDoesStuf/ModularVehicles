--[[
	PropellerVisuals
	Purely cosmetic, and entirely client-side: spins the blades of every propeller on every vehicle.

	The blades and hub are the "Detail" parts welded onto the (hidden) propeller disc, see
	Details.luau. Here each weld's C0 is turned about the propeller's axle every frame, so nothing
	about the physics, the collision or the server's copy changes.

	  spin speed   follows how hard the propeller is pushing for the local driver (Telemetry). For
	               everyone else's vehicle that isn't known on this client, so an occupied vehicle's
	               propellers turn at a steady medium speed and an empty one's stand still.
	  speeding up  the blades spin up and wind down smoothly instead of snapping
	  direction    neighbouring propellers turn opposite ways (diagonal pairs match, like a quadcopter)
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local Telemetry = require(script.Parent.Telemetry)

local PropellerVisuals = {}

local MAX_SPIN = 40 -- rad/s at full thrust (about 380 rpm). Much faster and the blades look like they strobe
local OCCUPIED_LEVEL = 0.6 -- thrust level shown for a vehicle somebody else is driving
local SPIN_RESPONSE = 5 -- how quickly the spin catches up with its target (per second)
local TELEMETRY_MAX_AGE = 0.25
local RESCAN_EVERY = 1 -- seconds; blade parts can arrive a moment after the propeller itself

type Entry = {
	angle: number,
	rate: number,
	welds: { Weld },
	bases: { [Weld]: CFrame }, -- each weld's resting C0
	nextScan: number,
}

local entries: { [BasePart]: Entry } = {}

local function scanBlades(propeller: BasePart, entry: Entry)
	local welds = {}
	for _, child in propeller:GetChildren() do
		if child.Name == "Detail" then
			local weld = child:FindFirstChildOfClass("Weld")
			if weld then
				if not entry.bases[weld] then
					entry.bases[weld] = weld.C0
				end
				table.insert(welds, weld)
			end
		end
	end
	entry.welds = welds
	entry.nextScan = os.clock() + RESCAN_EVERY
end

local function getEntry(propeller: BasePart): Entry
	local entry = entries[propeller]
	if not entry then
		entry = { angle = 0, rate = 0, welds = {}, bases = {}, nextScan = 0 }
		entries[propeller] = entry
	end
	return entry
end

local function updatePropeller(body: BasePart, propeller: BasePart, occupied: boolean, dt: number)
	local entry = getEntry(propeller)
	if os.clock() >= entry.nextScan then
		scanBlades(propeller, entry)
	end

	local level = Telemetry.thrust(propeller, TELEMETRY_MAX_AGE)
	if level == nil then
		level = if occupied then OCCUPIED_LEVEL else 0
	end
	if body.Anchored then
		level = 0 -- build mode: the vehicle is frozen, so are its blades
	end

	-- diagonal propellers turn the same way, neighbours the opposite way
	local offset = body.CFrame:PointToObjectSpace(propeller.Position)
	local handed = if (offset.X > 0) == (offset.Z > 0) then 1 else -1

	entry.rate += (level * MAX_SPIN * handed - entry.rate) * math.min(1, dt * SPIN_RESPONSE)
	entry.angle = (entry.angle + entry.rate * dt) % (2 * math.pi)

	-- the axle is the propeller's local X axis
	local spin = CFrame.Angles(entry.angle, 0, 0)
	for _, weld in entry.welds do
		local base = entry.bases[weld]
		if base and weld.Parent then
			weld.C0 = spin * base
		end
	end
end

local function onRender(dt: number)
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		local body = vehicle.PrimaryPart
		if body then
			local seat = vehicle:FindFirstChild("DriverSeat")
			local occupied = seat ~= nil and seat:IsA("VehicleSeat") and seat.Occupant ~= nil
			for _, child in vehicle:GetChildren() do
				if child:IsA("BasePart") and child:GetAttribute("Kind") == "propeller" then
					updatePropeller(body, child, occupied, dt)
				end
			end
		end
	end

	-- forget propellers that are gone
	for propeller in entries do
		if not propeller:IsDescendantOf(workspace) then
			entries[propeller] = nil
		end
	end
end

function PropellerVisuals.init()
	RunService.RenderStepped:Connect(onRender)
end

return PropellerVisuals
