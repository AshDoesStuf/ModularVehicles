--[[
	Weapons
	Release Bolt: everything that is only held on through the bolt flies off when its key is pressed.
	Boosters and Warheads in that chunk then come alive. The bolt itself stays on the vehicle.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Crew = require(Shared.Crew)
local Towline = require(Shared.Towline)
local Drivetrain = require(Shared.Drivetrain)
local Grid = require(Shared.Grid)
local Remotes = require(Shared.Remotes)

local Assembly = require(script.Parent.Assembly)
local Damage = require(script.Parent.Damage)
local Destructibles = require(script.Parent.Destructibles)
local Melee = require(script.Parent.Melee)
local Missiles = require(script.Parent.Missiles)
local Structure = require(script.Parent.Structure)
local PvP = require(script.Parent.PvP)
local Sounds = require(script.Parent.Sounds)
local VehicleService = require(script.Parent.VehicleService)

local Weapons = {}

local cfg = Config.Weapons
local lastPress: { [Player]: number } = {}

-- `source` says whose blast it is (PvP), and is removed
local function detonate(source: BasePart, radius: number?, damage: number?)
	local position = source.Position
	local blastRadius = radius or cfg.BlastRadius
	local blastDamage = damage or cfg.BlastDamage

	-- looks only: no pressure and no broken joints, damage goes through Damage below
	local explosion = Instance.new("Explosion")
	explosion.Position = position
	explosion.BlastRadius = blastRadius
	explosion.BlastPressure = 0
	explosion.DestroyJointRadiusPercent = 0
	explosion.ExplosionType = Enum.ExplosionType.NoCraters
	explosion.Parent = workspace
	Sounds.play("Explosion", position)
	Destructibles.blast(position, blastRadius, blastDamage)

	local hits = {}
	for _, part in workspace:GetPartBoundsInRadius(position, blastRadius) do
		local vehicle = part.Parent
		if vehicle and CollectionService:HasTag(vehicle, Config.Tags.Vehicle) and PvP.allows(vehicle, part, source) then
			table.insert(hits, { vehicle = vehicle, part = part })
		end
	end
	local shooter = source:GetAttribute("OwnerId")
	local landed = false -- on somebody else's vehicle
	for _, hit in hits do
		local falloff = math.clamp((hit.part.Position - position).Magnitude / blastRadius, 0, 1)
		if Damage.hit(hit.vehicle, hit.part, blastDamage * (1 - falloff / 2)) then
			landed = landed or hit.vehicle:GetAttribute("OwnerId") ~= shooter
		end
	end
	local shooterPlayer = if landed and shooter then Players:GetPlayerByUserId(shooter) else nil
	if shooterPlayer then
		Remotes.HitMarker:FireClient(shooterPlayer)
	end
	source:Destroy()
end

local function arm(warhead: BasePart, chunk: { BasePart }, launcher: Model)
	local done = false
	task.delay(cfg.ArmDelay, function()
		for _, part in chunk do
			if part.Parent then
				part.Touched:Connect(function(other)
					if done or not warhead.Parent or not other.CanCollide then
						return
					end
					if table.find(chunk, other) or other:IsDescendantOf(launcher) then
						return
					end
					done = true
					detonate(warhead)
				end)
			end
		end
	end)
end

local function boost(booster: BasePart)
	local root = booster.AssemblyRootPart
	if not root then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Parent = booster
	local force = Instance.new("VectorForce")
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.ApplyAtCenterOfMass = true -- flies straight wherever the booster sits
	-- pushes toward the face it is mounted on, so put it on the back of the projectile
	force.Force = -booster.CFrame.UpVector * root.AssemblyMass * cfg.BoostAccel
		+ Vector3.new(0, root.AssemblyMass * workspace.Gravity, 0) / 2
	force.Parent = booster
	Debris:AddItem(force, cfg.BoostTime)
	Debris:AddItem(attachment, cfg.BoostTime)
end

-- "Release as vehicle": the load becomes a free build of the owner's instead of debris. With a Computer
-- aboard it is flagged Drone, and the owner's client runs it (client/DroneController).
-- Returns nil when it can't (owner gone, or at their vehicle limit).
local function launch(vehicle: Model, chunk: { BasePart }): Model?
	local owner = Players:GetPlayerByUserId(vehicle:GetAttribute("OwnerId") or 0)
	local body = vehicle.PrimaryPart
	if not owner or not body or #VehicleService.list(owner) >= Config.Vehicles.MaxPerPlayer then
		return nil
	end
	local velocity = body.AssemblyLinearVelocity
	local launched = VehicleService.addBuild(owner, vehicle)
	local origin = launched.PrimaryPart :: BasePart
	local computer = false
	for _, part in chunk do
		part:SetAttribute("Heart", nil)
		part.Parent = launched
		computer = computer or part:GetAttribute("Kind") == "computer"
	end
	-- same facing as the carrier, but centred on the load
	local heart = Structure.heart(launched) :: BasePart
	origin.CFrame = body.CFrame.Rotation + heart.Position
	local _, size = Grid.measure(origin.CFrame, heart)
	origin:SetAttribute("GridBox", size)
	Structure.tie(launched)
	Drivetrain.refresh(launched)
	Drivetrain.refresh(vehicle)

	launched:SetAttribute("Building", false)
	launched:SetAttribute("Drone", computer)
	launched:SetAttribute("HomeId", vehicle:GetAttribute("VehicleId"))
	Damage.mute(launched, 0.5)
	origin.Anchored = false
	origin.AssemblyLinearVelocity = velocity
	pcall(origin.SetNetworkOwner, origin, owner)
	return launched
end

local function fire(vehicle: Model, bolt: BasePart)
	local chunk = Assembly.heldBy(vehicle, bolt)
	if #chunk == 0 then
		return
	end
	local inChunk = {}
	for _, part in chunk do
		inChunk[part] = true
	end
	-- cut only between the chunk and the rest, so the chunk stays in one piece
	for _, weld in vehicle:GetDescendants() do
		if weld:IsA("WeldConstraint") and (inChunk[weld.Part0] or false) ~= (inChunk[weld.Part1] or false) then
			weld:Destroy()
		end
	end

	local direction = bolt.CFrame.UpVector
	Damage.mute(vehicle, 0.3)
	local launched = if bolt:GetAttribute("AsVehicle") then launch(vehicle, chunk) else nil
	if not launched then
		Damage.detach(vehicle, chunk)
		for _, part in chunk do
			Debris:AddItem(part, cfg.FiredLifetime)
		end
	end

	-- a Seeker takes over the flight; a chunk released as a vehicle is flown by its owner instead
	local seeker: BasePart? = nil
	local boosters, warheads = 0, {}
	for _, part in chunk do
		local kind = part.Parent and part:GetAttribute("Kind")
		if kind == "seeker" and not launched then
			seeker = part
		elseif kind == "booster" then
			boosters += 1
		elseif kind == "warhead" then
			table.insert(warheads, part)
		end
	end
	local guided = seeker ~= nil and boosters > 0

	local boosted = {}
	for _, part in chunk do
		if part.Parent then
			local root = part.AssemblyRootPart
			if root and not boosted[root] then
				boosted[root] = true
				-- a launched vehicle stays with its owner's client, which flies it
				if not launched then
					pcall(root.SetNetworkOwner, root, nil)
				end
				root.AssemblyLinearVelocity += direction * cfg.EjectSpeed
			end
		end
	end
	for _, part in chunk do
		if part.Parent and part:GetAttribute("Kind") == "booster" then
			if not guided then
				boost(part)
			end
		elseif part.Parent and part:GetAttribute("Kind") == "warhead" then
			arm(part, chunk, vehicle)
		end
	end
	if guided then
		Missiles.launch(seeker :: BasePart, chunk, vehicle, boosters, function()
			for _, warhead in warheads do
				if warhead.Parent then
					detonate(warhead)
				end
			end
		end)
	end
end

type Shell = { part: BasePart, velocity: Vector3, expires: number, params: RaycastParams }
local shells: { Shell } = {}
local readyAt = setmetatable({}, { __mode = "k" }) -- per cannon

local function shoot(vehicle: Model, cannon: BasePart)
	if os.clock() < (readyAt[cannon] or 0) then
		return
	end
	readyAt[cannon] = os.clock() + cfg.Reload
	local forward = cannon.CFrame.LookVector

	-- muzzle flash: made here so that everybody sees it
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 190, 80)
	light.Brightness = 6
	light.Range = 14
	light.Parent = cannon
	Debris:AddItem(light, Config.Feedback.MuzzleTime)
	Sounds.play("Cannon", cannon.Position)

	local shell = Instance.new("Part")
	shell.Shape = Enum.PartType.Ball
	shell.Size = Vector3.new(0.7, 0.7, 0.7)
	shell.Color = Color3.fromRGB(255, 190, 80)
	shell.Material = Enum.Material.Neon
	shell.Anchored = true -- moved by hand in stepShells, so it can't pass through things
	shell.CanCollide = false
	shell.CanTouch = false
	shell.CanQuery = false
	shell.Position = cannon.Position + forward * 3.5
	shell:SetAttribute("OwnerId", vehicle:GetAttribute("OwnerId"))
	shell.Parent = workspace

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { vehicle }
	params.RespectCanCollide = true
	table.insert(shells, {
		part = shell,
		velocity = forward * cfg.ShellSpeed + cannon.AssemblyLinearVelocity,
		expires = os.clock() + cfg.ShellLifetime,
		params = params,
	})
end

local function stepShells(dt: number)
	for index = #shells, 1, -1 do
		local shell = shells[index]
		local part = shell.part
		if not part.Parent or os.clock() > shell.expires then
			part:Destroy()
			table.remove(shells, index)
			continue
		end
		shell.velocity += Vector3.new(0, -workspace.Gravity * cfg.ShellGravity * dt, 0)
		local move = shell.velocity * dt
		local result = workspace:Raycast(part.Position, move, shell.params)
		if result then
			part.Position = result.Position
			part.AssemblyLinearVelocity = shell.velocity -- PvP reads it
			table.remove(shells, index)
			detonate(part, cfg.ShellRadius, cfg.ShellDamage)
		else
			part.Position += move
		end
	end
end

-- The owner fires from the driver's seat or by remote, unless somebody sits in a gunner seat
local function mayFire(player: Player, vehicle: Model): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	local gunners = Crew.sitters(vehicle, Crew.WEAPONS)
	if #gunners > 0 then
		return table.find(gunners, humanoid) ~= nil
	end
	if vehicle:GetAttribute("OwnerId") ~= player.UserId then
		return false
	end
	local seat = humanoid.SeatPart
	return (vehicle:GetAttribute("Drone") == true and vehicle:GetAttribute("OwnerId") == player.UserId) or vehicle:GetAttribute("RemoteBy") == player.UserId or (seat ~= nil and seat.Name == "DriverSeat" and seat.Parent == vehicle)
end

-- The owner releases bolts, unless somebody sits in a seat that has them
local function mayRelease(player: Player, vehicle: Model): boolean
	local sitters = Crew.sitters(vehicle, Crew.BOLTS)
	if #sitters > 0 then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		return humanoid ~= nil and humanoid.Health > 0 and table.find(sitters, humanoid) ~= nil
	end
	return table.find(VehicleService.list(player), vehicle) ~= nil
end

local function onFire(player: Player, vehicle: any, key: any, towed: any)
	if typeof(vehicle) ~= "Instance" or not CollectionService:HasTag(vehicle, Config.Tags.Vehicle) then
		return
	end
	if vehicle:GetAttribute("Building") or not mayFire(player, vehicle) then
		return
	end
	-- `towed`: the driver has switched to what is behind their Control Hitch
	for _, target in if towed == true then Towline.controlled(vehicle) else { vehicle } do
		if target ~= vehicle and #Crew.sitters(target, Crew.WEAPONS) > 0 then
			continue -- its own gunner has these
		end
		for _, cannon in target:GetChildren() do
			if cannon:GetAttribute("Kind") == "cannon" and (cannon:GetAttribute("FireKey") or 1) == key then
				shoot(target, cannon)
			end
			local kind = cannon:GetAttribute("Kind")
			if (kind == "saw" or kind == "flamethrower") and (cannon:GetAttribute("FireKey") or 1) == key then
				Melee.press(cannon)
			end
		end
	end
end

local function onRelease(player: Player, vehicle: any, slot: any, towed: any)
	if typeof(vehicle) ~= "Instance" or not CollectionService:HasTag(vehicle, Config.Tags.Vehicle) then
		return
	end
	if not mayRelease(player, vehicle) then
		return
	end
	if vehicle:GetAttribute("Building") or os.clock() - (lastPress[player] or 0) < cfg.Cooldown then
		return
	end
	lastPress[player] = os.clock()
	for _, target in if towed == true then Towline.controlled(vehicle) else { vehicle } do
		if target ~= vehicle and not mayRelease(player, target) then
			continue
		end
		for _, bolt in target:GetChildren() do
			if bolt:GetAttribute("Kind") == "bolt" and (bolt:GetAttribute("Control") or 1) == slot then
				fire(target, bolt)
			end
		end
		Drivetrain.refresh(target)
	end
end

function Weapons.init()
	Remotes.Release.OnServerEvent:Connect(onRelease)
	Remotes.Fire.OnServerEvent:Connect(onFire)
	RunService.Heartbeat:Connect(stepShells)
	Missiles.init()
	Melee.init()
	Players.PlayerRemoving:Connect(function(player)
		lastPress[player] = nil
	end)
end

return Weapons
