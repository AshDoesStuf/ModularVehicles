--[[
	DamageVisuals
	Shows how hurt a vehicle is. The server (see server/Damage) keeps every part's Health and MaxHealth
	attributes, and the vehicle's IntegrityMax (all the parts' MaxHealth added up when it left build mode).

	  - A part darkens toward char as its health falls, and smokes once it is low. This is worked out on
	    each client from the replicated attributes, so everyone sees every vehicle's damage, not only the
	    driver. A part that has broken off keeps its scorch marks but stops smoking.
	  - While you drive (or remote-control, or keep running) a damaged vehicle, an Integrity bar above the
	    speed readout shows how much of the vehicle's health is left. Parts that came off count as lost.
	    It is only there while the vehicle is damaged.

	Repair happens on the server: going back into build mode restores every part (Config.Damage.RepairInBuild).
	DriveController calls step() every frame while a session runs and clear() when it ends; Main calls init().
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local HUD = require(script.Parent.HUD)
local Skin = require(script.Parent.Skin)
local Space = require(script.Parent.Space)

local DamageVisuals = {}

local cfg = Config.Damage.Visuals

local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dng"
local CHECK_INTERVAL = 0.25 -- seconds between sums of the vehicle's health (it only changes in crashes)

local GOOD = Color3.fromRGB(90, 220, 130)
local WARN = Color3.fromRGB(255, 180, 60)
local BAD = Color3.fromRGB(230, 70, 60)

local originalColor: { [BasePart]: Color3 } = setmetatable({}, { __mode = "k" })
local watched: { [BasePart]: boolean } = setmetatable({}, { __mode = "k" })

----------------------------------------------------------------------------------------------------
-- Parts
----------------------------------------------------------------------------------------------------

local function newSmoke(part: BasePart): ParticleEmitter
	local size = math.clamp(math.max(part.Size.X, part.Size.Y, part.Size.Z) * 0.5, 0.8, 3)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "DamageSmoke"
	emitter.Texture = SMOKE_TEXTURE
	emitter.Color = ColorSequence.new(Color3.fromRGB(70, 70, 74))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.6),
		NumberSequenceKeypoint.new(1, size * 1.8),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(1, 2)
	emitter.Speed = NumberRange.new(2, 4)
	emitter.SpreadAngle = Vector2.new(25, 25)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.LockedToPart = false
	emitter.Rate = 0
	emitter.Parent = part
	return emitter
end

local function removeSmoke(part: BasePart)
	local smoke = part:FindFirstChild("DamageSmoke")
	if smoke then
		smoke:Destroy()
	end
end

-- Draws a part the way its health says: untouched at full health, darker and (when low) smoking below that
local function refresh(part: BasePart)
	local health, max = part:GetAttribute("Health"), part:GetAttribute("MaxHealth")
	local fraction = 1
	if typeof(health) == "number" and typeof(max) == "number" and max > 0 then
		fraction = math.clamp(health / max, 0, 1)
	end

	if fraction >= 1 then
		local original = originalColor[part]
		if original then
			part.Color = original
			originalColor[part] = nil
		end
		removeSmoke(part)
		return
	end

	local original = originalColor[part]
	if not original then
		original = part.Color
		originalColor[part] = original
	end
	part.Color = original:Lerp(cfg.Char, (1 - fraction) * cfg.DarkenMax)

	if fraction <= cfg.SmokeBelow and part:GetAttribute("Debris") ~= true then
		local smoke = part:FindFirstChild("DamageSmoke") :: ParticleEmitter?
		if not smoke then
			smoke = newSmoke(part)
		end
		smoke.Rate = math.max(2, cfg.SmokeMaxRate * (1 - fraction / cfg.SmokeBelow))
	else
		removeSmoke(part)
	end
end

local function watchPart(part: BasePart)
	if watched[part] then
		return
	end
	watched[part] = true
	-- the signals belong to the part, so they go when it does, and a part that comes off the vehicle is still drawn
	part:GetAttributeChangedSignal("Health"):Connect(function()
		refresh(part)
	end)
	part:GetAttributeChangedSignal("MaxHealth"):Connect(function()
		refresh(part)
	end)
	part:GetAttributeChangedSignal("Debris"):Connect(function()
		refresh(part)
	end)
	refresh(part)
end

local function watchVehicle(vehicle: Instance)
	if not vehicle:IsA("Model") then
		return
	end
	local function consider(child: Instance)
		if child:IsA("BasePart") then
			watchPart(child)
		end
	end
	vehicle.ChildAdded:Connect(consider)
	for _, child in vehicle:GetChildren() do
		consider(child)
	end
end

function DamageVisuals.init()
	if not cfg.Enabled then
		return
	end
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		watchVehicle(vehicle)
	end
	CollectionService:GetInstanceAddedSignal(Config.Tags.Vehicle):Connect(watchVehicle)
end

----------------------------------------------------------------------------------------------------
-- The Integrity bar
----------------------------------------------------------------------------------------------------

local gui: ScreenGui?
local frame: Frame
local fill: Frame
local label: TextLabel
local lastCheck = 0

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "VehicleIntegrity"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui:SetAttribute("SpaceYields", true) -- it moves for the others (see place)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -16) -- see place
	frame:SetAttribute("SkinMoves", true)
	frame.Size = UDim2.fromOffset(220, 22)
	frame.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	frame.BackgroundTransparency = 0.25
	frame.BorderSizePixel = 0
	frame.Parent = gui
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

	fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = GOOD
	fill.BackgroundTransparency = 0.35
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = frame
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 8)

	label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 13
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.6
	label.Parent = frame
end

-- bottom middle, as low as it goes without covering the speed readout or any other panel
local function place()
	local screen = gui :: ScreenGui
	local moved = Skin.moved(frame, "VehicleIntegrity")
	if moved then
		frame.AnchorPoint, frame.Position = moved.AnchorPoint, moved.Position
		return
	end
	local screenBottom = screen.AbsolutePosition.Y + screen.AbsoluteSize.Y
	local at, size = frame.AbsolutePosition, frame.AbsoluteSize
	if size.X <= 0 then
		return -- not laid out yet
	end
	local boxes = Space.panels(screen)
	local readout = HUD.box()
	if readout then
		table.insert(boxes, readout)
	end
	local bottom = Space.above(boxes, at.X, at.X + size.X, screenBottom - 16, size.Y, 8)
	frame.Position = UDim2.new(0.5, 0, 1, bottom - screenBottom)
end

local function hide()
	if gui then
		gui.Enabled = false
	end
end

local function show(integrity: number)
	if not gui then
		build()
	end
	local colour = if integrity > 0.5
		then WARN:Lerp(GOOD, (integrity - 0.5) / 0.5)
		else BAD:Lerp(WARN, integrity / 0.5)
	fill.Size = UDim2.fromScale(integrity, 1)
	fill.BackgroundColor3 = colour
	label.Text = `Integrity {math.floor(integrity * 100 + 0.5)}%`
	local screen = gui
	if screen then
		screen.Enabled = true
		place()
	end
end

function DamageVisuals.step(ctx)
	if not cfg.Enabled or not cfg.ShowIntegrity or not ctx or not ctx.body then
		return
	end
	local now = os.clock()
	if now - lastCheck < CHECK_INTERVAL then
		return
	end
	lastCheck = now

	local vehicle = ctx.body.Parent
	local max = if vehicle then vehicle:GetAttribute("IntegrityMax") else nil
	if not vehicle or typeof(max) ~= "number" or max <= 0 then
		hide()
		return
	end
	local total = 0
	for _, child in vehicle:GetChildren() do
		if child:IsA("BasePart") then
			local health = child:GetAttribute("Health")
			if typeof(health) == "number" then
				total += health
			end
		end
	end
	local integrity = math.clamp(total / max, 0, 1)
	if integrity >= 0.995 then
		hide()
	else
		show(integrity)
	end
end

function DamageVisuals.clear()
	lastCheck = 0
	hide()
end

return DamageVisuals
