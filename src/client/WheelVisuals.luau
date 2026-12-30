--[[
	WheelVisuals
	Purely cosmetic, and entirely client-side: every client draws its own wheels for every vehicle.

	The real wheel is a rigid, colliding part welded to the vehicle, so it can't spin or steer.
	Here it is hidden locally and replaced by a decoration (tyre, rim, spokes, hub) that is
	repositioned every frame to:
	  spin     at the wheel's real rolling speed, from the vehicle's motion
	  steer    exactly as the physics does for the local driver (Telemetry), otherwise estimated
	           from the vehicle's yaw rate with a simple bicycle model
	  droop    follow the ground: hang down over dips and when airborne, tuck up over bumps

	Nothing here touches physics, so it can't affect handling.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local Telemetry = require(script.Parent.Telemetry)

local WheelVisuals = {}

local DEFAULT_RADIUS = 1.6
local TELEMETRY_MAX_AGE = 0.25
local MAX_ESTIMATED_STEER = math.rad(35)
local NO_GROUND_DROOP = 0.7 -- fraction of travel a wheel hangs down when nothing is below it

type Entry = {
	model: Model,
	spin: number,
	steer: number,
	droop: number,
}

local entries: { [BasePart]: Entry } = {}
local folder: Folder?
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
rayParams.IgnoreWater = true

local function getFolder(): Folder
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "VehicleWheelVisuals"
		folder.Parent = workspace
	end
	return folder
end

local function decorationPart(model: Model, shape: Enum.PartType, size: Vector3, color: Color3, material: Enum.Material, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model
	return part
end

-- A tyre with a rim, three spokes and a hub cap, so the rotation is easy to see.
local function buildModel(wheel: BasePart): Model
	local radius = wheel:GetAttribute("Radius") or DEFAULT_RADIUS
	local width = wheel.Size.X
	local model = Instance.new("Model")
	model.Name = "WheelVisual"

	local tyre = decorationPart(model, Enum.PartType.Cylinder, Vector3.new(width, radius * 2, radius * 2), wheel.Color, Enum.Material.SmoothPlastic, CFrame.identity)
	model.PrimaryPart = tyre

	local rimSize = radius * 1.25
	decorationPart(model, Enum.PartType.Cylinder, Vector3.new(width * 1.04, rimSize, rimSize), Color3.fromRGB(190, 195, 205), Enum.Material.Metal, CFrame.identity)
	for index = 0, 2 do
		decorationPart(model, Enum.PartType.Block, Vector3.new(width * 1.08, radius * 1.5, radius * 0.14), Color3.fromRGB(120, 125, 135), Enum.Material.Metal, CFrame.Angles(math.rad(index * 60), 0, 0))
	end
	local hubSize = radius * 0.4
	decorationPart(model, Enum.PartType.Cylinder, Vector3.new(width * 1.12, hubSize, hubSize), Color3.fromRGB(60, 64, 72), Enum.Material.Metal, CFrame.identity)

	model.Parent = getFolder()
	return model
end

local function hideRealWheel(wheel: BasePart)
	-- local only: the server's copy and everyone else's view are untouched
	local ok = pcall(function()
		wheel.LocalTransparencyModifier = 1
	end)
	if not ok then
		wheel.Transparency = 1
	end
end

local function removeEntry(wheel: BasePart)
	local entry = entries[wheel]
	if entry then
		entry.model:Destroy()
		entries[wheel] = nil
	end
end

local function getEntry(wheel: BasePart): Entry
	local entry = entries[wheel]
	if not entry then
		hideRealWheel(wheel)
		entry = { model = buildModel(wheel), spin = 0, steer = 0, droop = 0 }
		entries[wheel] = entry
	end
	return entry
end

-- Steering angle for the vehicle's steered wheels when the physics isn't telling us
local function estimatedSteer(body: BasePart, wheelbase: number): number
	local forwardSpeed = body.AssemblyLinearVelocity:Dot(body.CFrame.LookVector)
	if math.abs(forwardSpeed) < 2 then
		return 0
	end
	local yawRate = body.AssemblyAngularVelocity:Dot(body.CFrame.UpVector)
	local angle = math.atan(wheelbase * yawRate / forwardSpeed)
	return math.clamp(angle, -MAX_ESTIMATED_STEER, MAX_ESTIMATED_STEER)
end

local function wheelbaseOf(body: BasePart, wheels: { BasePart }): number
	local steerZ, steerCount, fixedZ, fixedCount = 0, 0, 0, 0
	local zMin, zMax = math.huge, -math.huge
	for _, wheel in wheels do
		local z = body.CFrame:PointToObjectSpace(wheel.Position).Z
		zMin, zMax = math.min(zMin, z), math.max(zMax, z)
		if wheel:GetAttribute("Steers") then
			steerZ += z
			steerCount += 1
		else
			fixedZ += z
			fixedCount += 1
		end
	end
	if steerCount > 0 and fixedCount > 0 then
		return math.max(math.abs(steerZ / steerCount - fixedZ / fixedCount), 1)
	end
	-- no steered + fixed pair: use how far apart the wheels are (the vehicle can be any shape)
	return math.max(zMax - zMin, 6)
end

-- Same sum as Behaviors/Spring, so the drawn wheels match the vehicle's spring modules
local function travelOf(vehicle: Model): number
	local travel = Config.Drive.SpringTravel
	for _, child in vehicle:GetChildren() do
		if child:GetAttribute("Kind") == "spring" then
			travel += child:GetAttribute("TravelBonus") or 0
		end
	end
	return math.clamp(travel, Config.Drive.MinTravel, Config.Drive.MaxTravel)
end

local function updateWheel(vehicle: Model, body: BasePart, wheel: BasePart, estimatedAngle: number, dt: number)
	local entry = getEntry(wheel)
	local radius = wheel:GetAttribute("Radius") or DEFAULT_RADIUS
	local up = body.CFrame.UpVector
	local travel = travelOf(vehicle)
	local reach = travel + Config.Drive.RideGap

	-- steering: the physics' own angle if the local driver is simulating this wheel
	local steerTarget = 0
	if wheel:GetAttribute("Steers") then
		steerTarget = Telemetry.steer(wheel, TELEMETRY_MAX_AGE) or estimatedAngle
	end
	entry.steer += (steerTarget - entry.steer) * math.min(1, dt * 14)

	-- spin: rolling speed along the wheel's heading, converted to angle about its axle.
	-- (up x heading) is the direction a wheel rolling forward turns about, so projecting it on
	-- the axle gives the right sign for wheels mounted either way round.
	-- (a wheel on an arm rolls along its own axle and has its own speed, since the arm moves; see
	-- Behaviors/Wheel. If its axle points at the ground it has no rolling direction, so it doesn't spin.)
	local axle = wheel.CFrame.RightVector
	local arm = (wheel:GetAttribute("Group") or 0) ~= 0
	local forward = body.CFrame.LookVector
	if arm then
		local roll = axle:Cross(up) * (wheel:GetAttribute("RollSign") or 1)
		forward = if roll.Magnitude > 0.2 then roll.Unit else Vector3.zero
	end
	local heading = CFrame.fromAxisAngle(up, entry.steer):VectorToWorldSpace(forward)
	local rollingSpeed = (if arm then wheel else body):GetVelocityAtPosition(wheel.Position):Dot(heading)
	local spinRate = rollingSpeed / radius * up:Cross(heading):Dot(axle)
	entry.spin = (entry.spin + spinRate * dt) % (2 * math.pi)

	-- droop: where is the ground relative to where the wheel rests?
	local held = vehicle:FindFirstChild("HeldCargo") -- not ground, see Loader
	local ignore: { Instance } = { vehicle, Players.LocalPlayer.Character :: Instance }
	if held and held:IsA("ObjectValue") and held.Value then
		table.insert(ignore, held.Value)
	end
	rayParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(wheel.Position, -up * (radius + reach + 2.5), rayParams)
	local droopTarget = reach * NO_GROUND_DROOP
	if hit then
		droopTarget = math.clamp(hit.Distance - radius, -travel * 0.5, reach + 2.5)
	end
	entry.droop += (droopTarget - entry.droop) * math.min(1, dt * 12)

	local position = wheel.Position - up * entry.droop
	local rotation = CFrame.fromAxisAngle(up, entry.steer) * wheel.CFrame.Rotation * CFrame.Angles(entry.spin, 0, 0)
	entry.model:PivotTo(CFrame.new(position) * rotation)
end

local function onRender(dt: number)
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		local body = vehicle.PrimaryPart
		if body then
			local wheels = {}
			for _, child in vehicle:GetChildren() do
				if child:GetAttribute("Kind") == "wheel" and child:IsA("BasePart") then
					table.insert(wheels, child)
				end
			end
			if #wheels > 0 then
				local estimated = estimatedSteer(body, wheelbaseOf(body, wheels))
				for _, wheel in wheels do
					updateWheel(vehicle, body, wheel, estimated, dt)
				end
			end
		end
	end

	-- drop visuals whose wheel (or whole vehicle) is gone
	for wheel in entries do
		if not wheel:IsDescendantOf(workspace) then
			removeEntry(wheel)
		end
	end
end

function WheelVisuals.init()
	RunService.RenderStepped:Connect(onRender)
end

return WheelVisuals