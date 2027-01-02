--[[
	Missiles
	Flies a released chunk that has a Seeker and at least one Booster. The target is picked at launch;
	the chunk is then steered at it until the fuel runs out. The nose is the way the Seeker faces.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)

local PvP = require(script.Parent.PvP)

local Missiles = {}

local cfg = Config.Missiles

type Missile = {
	seeker: BasePart,
	target: BasePart?,
	heading: Vector3,
	speed: number,
	accel: number,
	age: number,
	align: AlignOrientation,
	attachment: Attachment,
	params: RaycastParams,
	hit: () -> (),
}
local flying: { Missile } = {}

local function angleBetween(a: Vector3, b: Vector3): number
	return math.acos(math.clamp(a:Dot(b), -1, 1))
end

-- The vehicle closest to straight ahead and near, that this missile is allowed to damage
local function pickTarget(seeker: BasePart, heading: Vector3, launcher: Model): BasePart?
	local best: BasePart? = nil
	local bestScore = math.huge
	local cone = math.rad(cfg.LockAngle)
	local owner = launcher:GetAttribute("OwnerId")
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		local body = vehicle.PrimaryPart
		if vehicle == launcher or not body or vehicle:GetAttribute("Building") then
			continue
		end
		if not cfg.LockOwn and vehicle:GetAttribute("OwnerId") == owner then
			continue
		end
		local offset = body.Position - seeker.Position
		local distance = offset.Magnitude
		if distance < 1 or distance > cfg.LockRange then
			continue
		end
		local angle = angleBetween(heading, offset.Unit)
		if angle > cone or not PvP.allows(vehicle, body, seeker) then
			continue
		end
		local score = angle / cone + distance / cfg.LockRange
		if score < bestScore then
			best, bestScore = body, score
		end
	end
	return best
end

-- `heading` turned towards `wanted` by at most `step` radians
local function turn(heading: Vector3, wanted: Vector3, step: number): Vector3
	if angleBetween(heading, wanted) <= step then
		return wanted
	end
	local axis = heading:Cross(wanted)
	if axis.Magnitude < 1e-4 then -- dead behind: any sideways axis will do
		axis = heading:Cross(if math.abs(heading.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis)
	end
	return CFrame.fromAxisAngle(axis.Unit, step):VectorToWorldSpace(heading)
end

local function stop(missile: Missile)
	missile.align:Destroy()
	missile.attachment:Destroy()
end

local function step(dt: number)
	for index = #flying, 1, -1 do
		local missile = flying[index]
		local seeker = missile.seeker
		local root = seeker.Parent and seeker.AssemblyRootPart
		missile.age += dt
		-- out of fuel (or destroyed): let go, and it falls
		if not root or root.Anchored or missile.age > cfg.FuelTime then
			stop(missile)
			table.remove(flying, index)
			continue
		end

		local target = missile.target
		if target and target:IsDescendantOf(workspace) then
			local offset = target.Position - seeker.Position
			if offset.Magnitude > 0.1 then
				missile.heading = turn(missile.heading, offset.Unit, math.rad(cfg.TurnRate) * dt)
			end
		end
		missile.speed = math.min(missile.speed + missile.accel * dt, cfg.MaxSpeed)
		root.AssemblyLinearVelocity = missile.heading * missile.speed
		missile.align.PrimaryAxis = missile.heading

		-- Touched can miss at speed, so also look ahead of the nose
		if missile.age > Config.Weapons.ArmDelay then
			local ahead = missile.heading * (missile.speed * dt * 2 + seeker.Size.Y)
			if workspace:Raycast(seeker.Position, ahead, missile.params) then
				stop(missile)
				table.remove(flying, index)
				missile.hit()
			end
		end
	end
end

function Missiles.launch(seeker: BasePart, chunk: { BasePart }, launcher: Model, boosters: number, hit: () -> ())
	local root = seeker.AssemblyRootPart
	if not root then
		return
	end
	local heading = seeker.CFrame.UpVector

	local attachment = Instance.new("Attachment")
	attachment.CFrame = CFrame.Angles(0, 0, math.rad(90)) -- its axis is the Seeker's UpVector
	attachment.Parent = seeker

	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.AlignType = Enum.AlignType.PrimaryAxisParallel
	align.Attachment0 = attachment
	align.PrimaryAxis = heading
	align.MaxTorque = math.huge
	align.Responsiveness = 50
	align.Parent = seeker

	local ignore: { Instance } = { launcher }
	for _, part in chunk do
		table.insert(ignore, part)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true

	table.insert(flying, {
		seeker = seeker,
		target = pickTarget(seeker, heading, launcher),
		heading = heading,
		speed = math.max(root.AssemblyLinearVelocity:Dot(heading), 0),
		accel = cfg.Accel * boosters,
		age = 0,
		align = align,
		attachment = attachment,
		params = params,
		hit = hit,
	})
end

function Missiles.init()
	RunService.Heartbeat:Connect(step)
end

return Missiles
