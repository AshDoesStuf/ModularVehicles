--[[
	MarineVisuals
	Purely cosmetic, and entirely client-side: animates every vehicle's boat motors and rudders by
	turning the welds of their "Detail" parts (see the Role field in Details.luau).

	  Boat Motor  swivels with the steering, spins its propeller with the throttle (backwards in
	              reverse) and shakes its cowl while running
	  Rudder      swings its blade with the steering

	The local driver's inputs come from Telemetry. Anyone else's vehicle uses its seat's values.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local Telemetry = require(script.Parent.Telemetry)

local MarineVisuals = {}

local MOTOR_SWIVEL = math.rad(30)
local RUDDER_SWING = math.rad(35)
local MAX_SPIN = 35 -- rad/s at full throttle
local SWIVEL_RESPONSE = 7 -- per second
local SPIN_RESPONSE = 4
local IDLE_SHAKE = 0.008 -- studs
local RUN_SHAKE = 0.02 -- extra at full throttle
local TELEMETRY_MAX_AGE = 0.25
local RESCAN_EVERY = 1 -- seconds; details can arrive a moment after the part itself

-- points in the part's own space, matching Details.luau
local MOTOR_PIVOT = Vector3.new(-0.15, 0, 0)
local RUDDER_PIVOT = Vector3.new(-0.45, 0, 0)
local PROP_HUB = Vector3.new(0.8, -1.05, 0)

type Entry = {
	steer: number,
	rate: number,
	angle: number,
	welds: { [Weld]: string }, -- weld -> Role
	bases: { [Weld]: CFrame }, -- each weld's resting C0
	nextScan: number,
}

local entries: { [BasePart]: Entry } = {}

local function scan(part: BasePart, entry: Entry)
	table.clear(entry.welds)
	for _, child in part:GetChildren() do
		local role = child:GetAttribute("Role")
		local weld = child:FindFirstChildOfClass("Weld")
		if role and weld then
			entry.bases[weld] = entry.bases[weld] or weld.C0
			entry.welds[weld] = role
		end
	end
	entry.nextScan = os.clock() + RESCAN_EVERY
end

local function about(point: Vector3, rotation: CFrame): CFrame
	return CFrame.new(point) * rotation * CFrame.new(-point)
end

local function update(body: BasePart, part: BasePart, kind: string, seat: VehicleSeat?, dt: number)
	local entry = entries[part]
	if not entry then
		entry = { steer = 0, rate = 0, angle = 0, welds = {}, bases = {}, nextScan = 0 }
		entries[part] = entry
	end
	if os.clock() >= entry.nextScan then
		scan(part, entry)
	end

	local occupied = seat ~= nil and seat.Occupant ~= nil
	local throttle, steer = Telemetry.marine(part, TELEMETRY_MAX_AGE)
	local running = occupied or (throttle ~= nil and throttle ~= 0)
	if throttle == nil or steer == nil then
		throttle = if occupied then (seat :: VehicleSeat).ThrottleFloat else 0
		steer = if occupied then (seat :: VehicleSeat).SteerFloat else 0
	end
	if body.Anchored then -- build mode
		throttle, steer, running = 0, 0, false
	end

	entry.steer += (math.clamp(steer :: number, -1, 1) - entry.steer) * math.min(1, dt * SWIVEL_RESPONSE)
	entry.rate += ((throttle :: number) * MAX_SPIN - entry.rate) * math.min(1, dt * SPIN_RESPONSE)
	entry.angle = (entry.angle + entry.rate * dt) % (2 * math.pi)

	-- the back end goes the way you steer (right = right), whichever way round the part was mounted
	local side = if -part.CFrame.ZVector:Dot(body.CFrame.RightVector) < 0 then -1 else 1
	local motor = kind == "boatmotor"
	local turn = CFrame.Angles(0, entry.steer * side * (if motor then MOTOR_SWIVEL else RUDDER_SWING), 0)
	local swivel = about(if motor then MOTOR_PIVOT else RUDDER_PIVOT, turn)
	local spin = about(PROP_HUB, CFrame.Angles(entry.angle, 0, 0))

	local shake = CFrame.identity
	if running then
		local size = IDLE_SHAKE + RUN_SHAKE * math.abs(throttle :: number)
		local t = os.clock() * 45
		shake = CFrame.new(0, math.sin(t) * size, math.sin(t * 1.37) * size)
	end

	for weld, role in entry.welds do
		local base = entry.bases[weld]
		if weld.Parent then
			if role == "prop" then
				weld.C0 = swivel * spin * base
			elseif role == "cowl" then
				weld.C0 = swivel * shake * base
			else
				weld.C0 = swivel * base
			end
		end
	end
end

local function onRender(dt: number)
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		local body = vehicle.PrimaryPart
		if body then
			local found = vehicle:FindFirstChild("DriverSeat")
			local seat = if found and found:IsA("VehicleSeat") then found else nil
			for _, child in vehicle:GetChildren() do
				local kind = child:GetAttribute("Kind")
				if child:IsA("BasePart") and (kind == "boatmotor" or kind == "rudder") then
					update(body, child, kind, seat, dt)
				end
			end
		end
	end

	for part in entries do
		if not part:IsDescendantOf(workspace) then
			entries[part] = nil
		end
	end
end

function MarineVisuals.init()
	RunService.RenderStepped:Connect(onRender)
end

return MarineVisuals
