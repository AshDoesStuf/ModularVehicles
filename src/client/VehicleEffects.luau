--[[
	VehicleEffects
	Sound and particles for the vehicle the local player is driving (or keeping running):

	  engine note      one looping Sound, pitched by revs (speed against the current gear's top speed)
	                   and louder under throttle
	  rotor / jet      one looping Sound for propellers and jets, pitched and set by the throttle level
	  thruster         one looping Sound, louder the harder the strongest thruster is firing
	  tyre skid        one looping Sound, louder the more the tyres slide
	  exhaust flame    a ParticleEmitter on every firing thruster and jet, out of its nozzle
	  tyre smoke       a ParticleEmitter at the ground contact of every sliding wheel

	Sounds need asset ids: put them in Config.Effects.Sounds. An empty id means that sound is simply not
	played (nothing is guessed), the particles need no assets.

	Everything is created on this client only, from the same numbers the physics already works out
	(the VehicleSession context), so it costs the server nothing and other players do not see or hear
	it. DriveController calls step() every frame while a session runs and clear() when it ends.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local Propeller = require(script.Parent.Behaviors.Propeller)
local Telemetry = require(script.Parent.Telemetry)

local VehicleEffects = {}

local cfg = Config.Effects

local FIRE_TEXTURE = "rbxasset://textures/particles/fire_main.dng"
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dng"

type Entry = {
	emitter: ParticleEmitter,
	attachment: Attachment?, -- smoke sits on an attachment that follows the ground contact
	seen: number, -- the frame this entry was last driven (an entry nobody drove is switched off)
}

local enabled = cfg.Enabled
local sounds: { [string]: Sound } = {}
local emitters: { [BasePart]: Entry } = {}
local smoothed: { [string]: number } = {}
local currentBody: BasePart? = nil
local frame = 0

local function approach(current: number, target: number, dt: number, rate: number): number
	return current + (target - current) * math.min(1, dt * rate)
end

----------------------------------------------------------------------------------------------------
-- Sounds
----------------------------------------------------------------------------------------------------

local function getSound(name: string, body: BasePart): Sound?
	local sound = sounds[name]
	if sound and sound.Parent == body then
		return sound
	end
	local id = cfg.Sounds[name]
	if typeof(id) ~= "string" or id == "" then
		return nil
	end
	sound = Instance.new("Sound")
	sound.Name = "Vehicle" .. name
	sound.SoundId = id
	sound.Looped = true
	sound.Volume = 0
	sound.RollOffMaxDistance = cfg.RollOffMaxDistance
	sound.Parent = body
	sounds[name] = sound
	return sound
end

-- Sets a looping sound's volume (0 stops it) and pitch
local function driveSound(name: string, body: BasePart, volume: number, pitch: number?)
	local sound = getSound(name, body)
	if not sound then
		return
	end
	local audible = volume > 0.01
	if sound.Playing ~= audible then
		sound.Playing = audible
	end
	if audible then
		sound.Volume = volume * cfg.MasterVolume
		if pitch then
			sound.PlaybackSpeed = math.max(pitch, 0.05)
		end
	end
end

----------------------------------------------------------------------------------------------------
-- Particles
----------------------------------------------------------------------------------------------------

local function newExhaust(part: BasePart): Entry
	local diameter = math.max(math.min(part.Size.Y, part.Size.Z), 0.6)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "VehicleExhaust"
	emitter.Texture = FIRE_TEXTURE
	emitter.LightEmission = 1
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 235, 170), Color3.fromRGB(255, 110, 40))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, diameter * 0.9),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = cfg.Exhaust.Lifetime
	emitter.Speed = cfg.Exhaust.Speed
	emitter.SpreadAngle = Vector2.new(cfg.Exhaust.Spread, cfg.Exhaust.Spread)
	emitter.EmissionDirection = Enum.NormalId.Right
	emitter.LockedToPart = false
	emitter.Rate = 0
	emitter.Enabled = false
	emitter.Parent = part
	return { emitter = emitter, attachment = nil, seen = 0 }
end

local function newSmoke(wheel: BasePart): Entry
	local attachment = Instance.new("Attachment")
	attachment.Name = "VehicleSmokePoint"
	attachment.Parent = wheel

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "VehicleSmoke"
	emitter.Texture = SMOKE_TEXTURE
	emitter.Color = ColorSequence.new(cfg.Skid.Color)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 4),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.6, 1.1)
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(35, 35)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.LockedToPart = false
	emitter.Rate = 0
	emitter.Enabled = false
	emitter.Parent = attachment
	return { emitter = emitter, attachment = attachment, seen = 0 }
end

-- The entry for a part, made on first use (or again if its emitter was destroyed)
local function entryFor(part: BasePart, make: (BasePart) -> Entry): Entry
	local entry = emitters[part]
	if entry and entry.emitter.Parent ~= nil then
		return entry
	end
	entry = make(part)
	emitters[part] = entry
	return entry
end

-- Sets an exhaust's strength (0..1 and above for boost) and which end of the part it blows out of
local function driveExhaust(part: BasePart, strength: number, direction: Enum.NormalId)
	if strength <= 0.02 then
		local entry = emitters[part]
		if entry then
			entry.seen = frame
			entry.emitter.Enabled = false
		end
		return
	end
	local entry = entryFor(part, newExhaust)
	entry.seen = frame
	local emitter = entry.emitter
	if emitter.EmissionDirection ~= direction then
		emitter.EmissionDirection = direction
	end
	emitter.Rate = strength * cfg.Exhaust.MaxRate
	emitter.Enabled = true
end

----------------------------------------------------------------------------------------------------
-- Per frame
----------------------------------------------------------------------------------------------------

function VehicleEffects.clear()
	for _, sound in sounds do
		sound:Destroy()
	end
	table.clear(sounds)
	for _, entry in emitters do
		entry.emitter:Destroy()
		if entry.attachment then
			entry.attachment:Destroy()
		end
	end
	table.clear(emitters)
	table.clear(smoothed)
	currentBody = nil
end

-- The Settings menu switch
function VehicleEffects.setEnabled(on: boolean)
	enabled = on and cfg.Enabled
	if not enabled then
		VehicleEffects.clear()
	end
end

function VehicleEffects.step(ctx)
	if not enabled or not ctx or not ctx.scan then
		return
	end
	local body: BasePart = ctx.body
	if currentBody ~= body then
		VehicleEffects.clear()
		currentBody = body
	end
	frame += 1
	local dt: number = ctx.dt
	local modules = ctx.scan.modules

	-- engine note: revs are the speed against this gear's top speed (ctx.topSpeed already includes the
	-- gearing), so the pitch climbs through each gear and drops on a change
	local engine = cfg.Engine
	local engineVolume, enginePitch = 0, 1
	if ctx.engineThrust > 0 then
		local rev = 0
		if ctx.topSpeed > 0 then
			rev = math.clamp(math.abs(ctx.forwardSpeed) / ctx.topSpeed, 0, 1)
		end
		local load = math.abs(ctx.throttle)
		if #modules.track > 0 or #modules.hoverpad > 0 then
			load = math.max(load, math.abs(ctx.steer))
		end
		rev = math.max(rev, load * engine.ThrottleRev)
		local revs = approach(smoothed.engine or 0, rev, dt, engine.Response)
		smoothed.engine = revs
		engineVolume = engine.IdleVolume + (engine.MaxVolume - engine.IdleVolume) * math.max(load, revs * 0.6)
		enginePitch = engine.IdlePitch + (engine.MaxPitch - engine.IdlePitch) * revs
		if ctx.boosting then
			enginePitch += engine.BoostPitch
		end
	end
	driveSound("Engine", body, engineVolume, enginePitch)

	-- propellers and jets: one note, from the throttle level (W / S, holds when you let go)
	local rotor = cfg.Rotor
	local rotorVolume, rotorPitch = 0, 1
	if #modules.propeller + #modules.jet > 0 and ctx.thrustLevel > 0.01 then
		local level = approach(smoothed.rotor or 0, ctx.thrustLevel, dt, rotor.Response)
		smoothed.rotor = level
		rotorVolume = rotor.MinVolume + (rotor.MaxVolume - rotor.MinVolume) * level
		rotorPitch = rotor.IdlePitch + (rotor.MaxPitch - rotor.IdlePitch) * level
		if ctx.boosting then
			rotorPitch += rotor.BoostPitch
		end
	else
		smoothed.rotor = 0
	end
	driveSound("Rotor", body, rotorVolume, rotorPitch)

	-- jets: a flame out of the nozzle, which is the end opposite the way it pushes
	for _, jet in modules.jet do
		local direction = Propeller.direction(jet, ctx.forward, ctx.up)
		local strength = 0
		local nozzle = Enum.NormalId.Left
		if direction then
			strength = (Telemetry.thrust(jet, 0.25) or 0) * ctx.boost
			nozzle = if direction:Dot(jet.CFrame.RightVector) > 0 then Enum.NormalId.Left else Enum.NormalId.Right
		end
		driveExhaust(jet, strength, nozzle)
	end

	-- thrusters: the nozzle is the part's +X face (see Behaviors/Thruster)
	local strongest = 0
	for _, thruster in modules.thruster do
		local state = ctx.state[thruster]
		local level = if state then state.level or 0 else 0
		strongest = math.max(strongest, level)
		driveExhaust(thruster, level, Enum.NormalId.Right)
	end
	local thrusterVolume = 0
	if strongest > 0.02 then
		thrusterVolume = cfg.Thruster.Volume * strongest
	end
	driveSound("Thruster", body, thrusterVolume, cfg.Thruster.Pitch)

	-- tyre smoke and the skid sound: Behaviors/Wheel leaves how hard each tyre slides in state.skid
	local skidCfg = cfg.Skid
	local worstSkid = 0
	for _, wheel in modules.wheel do
		local state = ctx.state[wheel]
		local hit = state and state.hit
		local skid = 0
		if hit and ctx.speed > skidCfg.MinSpeed then
			skid = state.skid or 0
		end
		worstSkid = math.max(worstSkid, skid)
		if skid > 0.05 then
			local entry = entryFor(wheel, newSmoke)
			entry.seen = frame
			if entry.attachment then
				entry.attachment.WorldPosition = hit.Position
			end
			entry.emitter.Rate = skid * skidCfg.MaxRate
			entry.emitter.Enabled = true
		elseif emitters[wheel] then
			emitters[wheel].seen = frame
			emitters[wheel].emitter.Enabled = false
		end
	end
	local skidLevel = approach(smoothed.skid or 0, worstSkid, dt, skidCfg.Response)
	smoothed.skid = skidLevel
	driveSound("Skid", body, skidLevel * skidCfg.Volume, 1)

	-- parts nobody drove this frame (cut off from the vehicle, or no longer in the scan) stop emitting
	for _, entry in emitters do
		if entry.seen ~= frame then
			entry.emitter.Enabled = false
		end
	end
end

return VehicleEffects
