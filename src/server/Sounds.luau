--[[
	Sounds
	One-off sounds played at a spot in the world, so everyone near it hears them. Which file and how
	loud is in Config.Effects (Sounds and OneShots), by name. An empty id leaves that sound out.

	  Sounds.play(name, position, scale?)   scale (0..1) turns this one down
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local Sounds = {}

local random = Random.new()

function Sounds.play(name: string, position: Vector3, scale: number?)
	local effects = Config.Effects
	local id = effects.Sounds[name]
	local settings = effects.OneShots[name]
	if not effects.Enabled or not id or id == "" or not settings then
		return
	end
	local point = Instance.new("Attachment")
	point.Position = position -- on Terrain, which sits at the origin, so this is the world position
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = settings.Volume * (scale or 1) * effects.MasterVolume
	-- a little different each time, so repeats don't sound robotic
	sound.PlaybackSpeed = settings.Pitch * random:NextNumber(0.92, 1.08)
	sound.RollOffMaxDistance = settings.Range or effects.RollOffMaxDistance
	sound.Parent = point
	point.Parent = workspace.Terrain
	sound:Play()
	Debris:AddItem(point, 4)
end

return Sounds
