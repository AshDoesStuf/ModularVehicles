--[[
	Sprint
	Hold Config.Sprint.Key (Left Shift) to run faster while you are on foot. It does nothing while you
	are seated, so it never clashes with Boost, which is on the same key.

	The normal walk speed is remembered when the sprint starts and put back when it ends, so anything
	else that changes WalkSpeed in between keeps working. Humanoid movement is simulated by the
	player's own client, so setting it here is enough.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local Sprint = {}

local player = Players.LocalPlayer
local enabled = true -- switched off in the Settings menu

-- humanoid -> the walk speed it had before the sprint started (only present while sprinting)
local sprinting: { [Humanoid]: number } = setmetatable({}, { __mode = "k" })

local function onStep()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	local wants = enabled
		and humanoid.SeatPart == nil
		and not UserInputService:GetFocusedTextBox()
		and UserInputService:IsKeyDown(Config.Sprint.Key)

	local normal = sprinting[humanoid]
	if wants and not normal then
		sprinting[humanoid] = humanoid.WalkSpeed
		humanoid.WalkSpeed *= Config.Sprint.Multiplier
	elseif not wants and normal then
		humanoid.WalkSpeed = normal
		sprinting[humanoid] = nil
	end
end

-- The Settings menu's switch: false stops sprinting (and ends one that is under way)
function Sprint.setEnabled(value: boolean)
	enabled = value
end

function Sprint.init()
	RunService.Heartbeat:Connect(onStep)
end

return Sprint
