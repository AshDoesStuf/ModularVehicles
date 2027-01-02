--[[
	Melee
	Close range weapons.
	  spike         passive: hurts what it is driven into, more the faster you are closing
	  saw           cuts whatever its blade is in while running
	  flamethrower  burns what is in front of it while running
	Saws and flamethrowers have an Activation property: 1 hold the fire key, 2 press it to toggle,
	3 always on (whenever the vehicle is out of build mode). All three point out of the face they are
	mounted on (+Y).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local Damage = require(script.Parent.Damage)
local Destructibles = require(script.Parent.Destructibles)
local PvP = require(script.Parent.PvP)

local Melee = {}

local cfg = Config.Melee
local HOLD, TOGGLE, ALWAYS = 1, 2, 3

type State = { lastPress: number, toggled: boolean, hit: { [Model]: number } }
local states = setmetatable({}, { __mode = "k" }) :: { [BasePart]: State }

local function stateOf(weapon: BasePart): State
	local state = states[weapon]
	if not state then
		state = { lastPress = -math.huge, toggled = false, hit = {} }
		states[weapon] = state
	end
	return state
end

-- The fire key is down (sent again and again while held, see client/Gunner)
function Melee.press(weapon: BasePart)
	local state = stateOf(weapon)
	local now = os.clock()
	-- a gap since the last message means the key was let go and pressed again
	if now - state.lastPress > cfg.HoldGrace then
		state.toggled = not state.toggled
	end
	state.lastPress = now
end

local function running(weapon: BasePart): boolean
	local state = stateOf(weapon)
	local mode = weapon:GetAttribute("Activation") or HOLD
	if mode == ALWAYS then
		return true
	elseif mode == TOGGLE then
		return state.toggled
	end
	return os.clock() - state.lastPress <= cfg.HoldGrace
end

local function flames(weapon: BasePart, on: boolean)
	local nozzle = weapon:FindFirstChild("Nozzle")
	if not nozzle then
		if not on then
			return
		end
		nozzle = Instance.new("Attachment")
		nozzle.Name = "Nozzle"
		nozzle.Position = Vector3.new(0, weapon.Size.Y / 2 + 0.3, 0)
		local fire = Instance.new("ParticleEmitter")
		fire.Name = "Flames"
		fire.EmissionDirection = Enum.NormalId.Top
		fire.Color = ColorSequence.new(Color3.fromRGB(255, 220, 90), Color3.fromRGB(220, 60, 20))
		fire.Size = NumberSequence.new(0.6, 3)
		fire.Transparency = NumberSequence.new(0.2, 1)
		fire.LightEmission = 0.8
		fire.Lifetime = NumberRange.new(0.3, 0.4)
		fire.Speed = NumberRange.new(cfg.Flame.Range / 0.4)
		fire.SpreadAngle = Vector2.new(10, 10)
		fire.Rate = 80
		fire.Parent = nozzle
		nozzle.Parent = weapon
	end
	local fire = nozzle:FindFirstChild("Flames") :: ParticleEmitter?
	if fire then
		fire.Enabled = on
	end
end

-- Hurts every other vehicle with a part among `parts`, once each
local function strike(owner: Model, weapon: BasePart, parts: { BasePart }, amount: number, cooldown: number)
	local state = stateOf(weapon)
	local now = os.clock()
	for _, part in parts do
		local vehicle = part.Parent
		if not vehicle or vehicle == owner or not CollectionService:HasTag(vehicle, Config.Tags.Vehicle) then
			continue
		end
		if now - (state.hit[vehicle] or -math.huge) < cooldown or not PvP.allows(vehicle, part, weapon) then
			continue
		end
		if Damage.hit(vehicle, part, amount) then
			state.hit[vehicle] = now
			local shooter = Players:GetPlayerByUserId(owner:GetAttribute("OwnerId") or 0)
			if shooter and vehicle:GetAttribute("OwnerId") ~= shooter.UserId then
				Remotes.HitMarker:FireClient(shooter)
			end
		end
	end
end

local function spike(vehicle: Model, weapon: BasePart)
	local velocity = weapon.AssemblyLinearVelocity
	local tip = weapon.CFrame * CFrame.new(0, cfg.Spike.Reach, 0)
	-- looks a little ahead: the server sees the crash late
	local parts = workspace:GetPartBoundsInBox(tip + velocity * cfg.Spike.LookAhead, cfg.Spike.Box)
	for _, part in parts do
		local closing = (velocity - part.AssemblyLinearVelocity):Dot(weapon.CFrame.UpVector)
		if closing >= cfg.Spike.MinSpeed then
			strike(vehicle, weapon, { part }, closing * cfg.Spike.DamagePerSpeed, cfg.Spike.Cooldown)
		end
	end
end

local function saw(vehicle: Model, weapon: BasePart)
	local blade = weapon.CFrame * CFrame.new(0, cfg.Saw.Reach, 0)
	strike(vehicle, weapon, workspace:GetPartBoundsInBox(blade, cfg.Saw.Box), cfg.Saw.Damage, 0)
	Destructibles.blast(blade.Position, cfg.Saw.Box.Y / 2, cfg.Saw.Damage)
end

local function flame(vehicle: Model, weapon: BasePart)
	local direction = weapon.CFrame.UpVector
	local origin = weapon.Position + direction * (weapon.Size.Y / 2)
	-- walls stop the fire
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { vehicle }
	params.RespectCanCollide = true
	local wall = workspace:Raycast(origin, direction * cfg.Flame.Range, params)
	local range = if wall then wall.Distance + 0.5 else cfg.Flame.Range

	local found: { BasePart } = {}
	for step = 1, 3 do
		local distance = math.min(cfg.Flame.Range * step / 3, range)
		local position = origin + direction * distance
		local radius = cfg.Flame.Radius * (0.5 + step / 6)
		for _, part in workspace:GetPartBoundsInRadius(position, radius) do
			table.insert(found, part)
		end
		Destructibles.blast(position, radius, cfg.Flame.Damage)
		if distance >= range then
			break
		end
	end
	strike(vehicle, weapon, found, cfg.Flame.Damage, cfg.Tick / 2)
end

local function step()
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		local live = vehicle:GetAttribute("Building") == false
		for _, weapon in vehicle:GetChildren() do
			local kind = weapon:GetAttribute("Kind")
			if kind == "spike" then
				if live then
					spike(vehicle, weapon)
				end
			elseif kind == "saw" or kind == "flamethrower" then
				if not live then
					stateOf(weapon).toggled = false
				end
				local on = live and running(weapon)
				weapon:SetAttribute("Active", on)
				if kind == "flamethrower" then
					flames(weapon, on)
				end
				if on then
					(if kind == "saw" then saw else flame)(vehicle, weapon)
				end
			end
		end
	end
end

function Melee.init()
	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		since += dt
		if since >= cfg.Tick then
			since = 0
			step()
		end
	end)
end

return Melee
