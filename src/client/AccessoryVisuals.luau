--[[
	AccessoryVisuals
	Lights the accessory modules (Catalog Module = "light"). Every client draws the lights of every
	vehicle from its LightsOn attribute, which the server flips when the owner presses Config.Keys.Lights.
	Cosmetic only.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local Crew = require(Shared.Crew)
local Players = game:GetService("Players")

local AccessoryVisuals = {}

local BRAKE_DECEL = 12 -- studs/s^2 of slowing that counts as braking

local motion = setmetatable({}, { __mode = "k" }) -- per vehicle: speed, time, braking

local function lightOf(part: BasePart, itemId: string): Light
	local light = part:FindFirstChild("AccessoryLight") :: Light?
	if light then
		return light
	end
	local class = if itemId == "headlight" then "SpotLight" else "PointLight"
	local new = Instance.new(class) :: any
	new.Name = "AccessoryLight"
	new.Color = part.Color
	if itemId == "headlight" then
		new.Face = Enum.NormalId.Top -- out of the face it is mounted on
		new.Angle = 70
	end
	new.Parent = part
	return new
end

local function isBraking(vehicle: Model, body: BasePart): boolean
	local now = os.clock()
	local speed = body.AssemblyLinearVelocity.Magnitude
	local last = motion[vehicle]
	if not last then
		motion[vehicle] = { speed = speed, time = now, braking = false }
		return false
	end
	local elapsed = now - last.time
	if elapsed >= 0.1 then
		last.braking = (last.speed - speed) / elapsed > BRAKE_DECEL
		last.speed, last.time = speed, now
	end
	return last.braking
end

local function update(vehicle: Model, body: BasePart)
	local on = vehicle:GetAttribute("LightsOn") == true
	local braking = isBraking(vehicle, body)
	for _, part in vehicle:GetChildren() do
		if part:GetAttribute("Kind") ~= "light" or not part:IsA("BasePart") then
			continue
		end
		local itemId = part:GetAttribute("ItemId")
		local light = lightOf(part, itemId)
		local lit = on
		local brightness = part:GetAttribute("Brightness") or 2
		if itemId == "tail_light" then
			-- lit dimly with the lights, brightly while braking (lights on or not)
			lit = on or braking
			brightness *= if braking then 2 else 0.6
		elseif itemId == "beacon" then
			-- follows the lights unless a Computer program has set it
			local flashing = vehicle:GetAttribute("BeaconOn")
			if flashing == nil then
				flashing = on
			end
			lit = flashing and os.clock() % 0.8 < 0.4
		end
		light.Range = part:GetAttribute("Range") or 16
		light.Brightness = brightness
		light.Enabled = lit
		part.Material = if lit then Enum.Material.Neon else Enum.Material.Glass
	end
end

function AccessoryVisuals.init()
	UserInputService.InputBegan:Connect(function(input, processed)
		local character = Players.LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local seat = humanoid and humanoid.SeatPart
		local key = if seat and seat.Name == "DriverSeat" then Crew.key(seat, "Lights", Config.Keys.Lights) else Config.Keys.Lights
		if not processed and input.KeyCode == key then
			Remotes.ToggleLights:FireServer()
		end
	end)
	RunService.RenderStepped:Connect(function()
		for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
			if vehicle.PrimaryPart then
				update(vehicle, vehicle.PrimaryPart)
			end
		end
	end)
end

return AccessoryVisuals
