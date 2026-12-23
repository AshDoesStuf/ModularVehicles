--[[
	Feedback
	Screen feedback for things that happen to you or because of you:

	  impact      the vehicle you are in (any seat, or by remote control) takes damage: the camera
	              shakes and the screen flashes red, both stronger for a bigger hit
	  hit marker  your Cannons or Warheads damaged somebody else's vehicle

	The server says when (Remotes.Impact, see server/Damage; Remotes.HitMarker, see server/Weapons).
	Both are switched off with *Sound & effects* in the Settings menu.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local RemoteControl = require(script.Parent.RemoteControl)

local Feedback = {}

local cfg = Config.Feedback
local player = Players.LocalPlayer

local enabled = true
local trauma = 0 -- 0..1: how much shaking is left
local applied = CFrame.identity -- this frame's shake, taken off again before the camera moves
local flash: Frame
local marker: Frame
local markerUntil = 0

local function riding(): Instance?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat and seat.Parent and CollectionService:HasTag(seat.Parent, Config.Tags.Vehicle) then
		return seat.Parent
	end
	return RemoteControl.vehicle()
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "VehicleFeedback"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = player:WaitForChild("PlayerGui")

	flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.fromRGB(200, 30, 20)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Parent = gui

	marker = Instance.new("Frame")
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.Position = UDim2.fromScale(0.5, 0.5)
	marker.Size = UDim2.fromOffset(32, 32)
	marker.BackgroundTransparency = 1
	marker.Visible = false
	marker.Parent = gui
	for _, rotation in { 45, -45 } do
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Position = UDim2.fromScale(0.5, 0.5)
		line.Size = UDim2.fromOffset(30, 3)
		line.Rotation = rotation
		line.BackgroundColor3 = Color3.new(1, 1, 1)
		line.BorderSizePixel = 0
		line.Parent = marker
		Instance.new("UIStroke", line).Transparency = 0.4
	end
end

-- only the shooter hears this one
local function ping()
	local id = Config.Effects.Sounds.HitMarker
	if id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = Config.Effects.OneShots.HitMarker.Volume * Config.Effects.MasterVolume
	sound.PlaybackSpeed = Config.Effects.OneShots.HitMarker.Pitch
	SoundService:PlayLocalSound(sound)
	sound:Destroy()
end

function Feedback.setEnabled(on: boolean)
	enabled = on
	if not on then
		trauma, markerUntil = 0, 0
	end
end

function Feedback.init()
	build()

	Remotes.Impact.OnClientEvent:Connect(function(vehicle, amount: number)
		if enabled and vehicle and vehicle == riding() then
			trauma = math.min(1, trauma + math.clamp(amount / cfg.FullImpact, cfg.MinShake, 1))
		end
	end)
	Remotes.HitMarker.OnClientEvent:Connect(function()
		if enabled then
			markerUntil = os.clock() + cfg.MarkerTime
			ping()
		end
	end)

	-- The shake goes on after the camera scripts (and CameraView) have placed the camera, and comes off
	-- before they next run, so it can't build up into a drift.
	RunService:BindToRenderStep("VehicleShakeUndo", Enum.RenderPriority.Camera.Value - 1, function()
		local camera = workspace.CurrentCamera
		if camera and applied ~= CFrame.identity then
			camera.CFrame *= applied:Inverse()
			applied = CFrame.identity
		end
	end)
	RunService:BindToRenderStep("VehicleShake", Enum.RenderPriority.Camera.Value + 2, function(dt: number)
		marker.Visible = os.clock() < markerUntil
		flash.BackgroundTransparency = 1 - trauma * cfg.FlashStrength
		local camera = workspace.CurrentCamera
		if trauma <= 0 or not camera then
			return
		end
		local angle = math.rad(cfg.ShakeAngle) * trauma * trauma
		local time = os.clock() * cfg.ShakeSpeed
		applied = CFrame.Angles(
			math.noise(time, 0) * angle,
			math.noise(time, 10) * angle,
			math.noise(time, 20) * angle
		)
		camera.CFrame *= applied
		trauma = math.max(0, trauma - dt / cfg.ShakeTime)
	end)
end

return Feedback
