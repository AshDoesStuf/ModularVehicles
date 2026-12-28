--[[
	HUD
	A small readout shown while driving:
	  line 1  speed
	  line 2  drivetrain, gear, wheels on the ground, boost, and altitude if the vehicle flies
	  line 3  (only with propellers or jets) their throttle level (W up, S down, holds), mass, "lift"
	          (the upward push at full throttle as a share of the vehicle's weight; 100% or more
	          means it can hover, and the hover throttle is shown), thrust now / at full, and
	          vertical speed.
]]

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local Propeller = require(script.Parent.Behaviors.Propeller)
local Space = require(script.Parent.Space)

local HUD = {}

local gui: ScreenGui?
local frame: Frame
local speedLabel: TextLabel
local infoLabel: TextLabel
local flightLabel: TextLabel
local hidden = false -- switched off in the Settings menu

local CAN_HOVER = Color3.fromRGB(90, 220, 130)
local CANT_HOVER = Color3.fromRGB(255, 170, 80)
local NEUTRAL = Color3.fromRGB(180, 190, 205)

local placedAt = 0
local HEIGHT_BASIC = 78
local HEIGHT_FLIGHT = 100

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "VehicleHUD"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui:SetAttribute("SpaceYields", true) -- it moves for the others (see place)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -16) -- see place
	frame:SetAttribute("SkinMoves", true)
	frame.Size = UDim2.fromOffset(420, HEIGHT_BASIC)
	frame.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	frame.BackgroundTransparency = 0.25
	frame.BorderSizePixel = 0
	frame.Parent = gui
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)

	speedLabel = Instance.new("TextLabel")
	speedLabel.BackgroundTransparency = 1
	speedLabel.Size = UDim2.new(1, 0, 0, 44)
	speedLabel.Position = UDim2.fromOffset(0, 4)
	speedLabel.Font = Enum.Font.GothamBold
	speedLabel.TextSize = 34
	speedLabel.TextColor3 = Color3.new(1, 1, 1)
	speedLabel.Parent = frame

	infoLabel = Instance.new("TextLabel")
	infoLabel.BackgroundTransparency = 1
	infoLabel.Size = UDim2.new(1, 0, 0, 22)
	infoLabel.Position = UDim2.fromOffset(0, 50)
	infoLabel.Font = Enum.Font.Gotham
	infoLabel.TextSize = 13
	infoLabel.TextColor3 = NEUTRAL
	infoLabel.Parent = frame

	flightLabel = Instance.new("TextLabel")
	flightLabel.BackgroundTransparency = 1
	flightLabel.Size = UDim2.new(1, 0, 0, 22)
	flightLabel.Position = UDim2.fromOffset(0, 72)
	flightLabel.Font = Enum.Font.GothamMedium
	flightLabel.TextSize = 13
	flightLabel.TextColor3 = NEUTRAL
	flightLabel.Visible = false
	flightLabel.Parent = frame
end

-- where the design puts the panel, if it was moved away from the bottom middle
local function designed(): GuiObject?
	local design = StarterGui:FindFirstChild("VehicleDesign")
	local screen = design and design:FindFirstChild("VehicleHUD")
	local id = frame:GetAttribute("SkinId")
	for _, element in if screen and id then screen:GetDescendants() else {} do
		if element:IsA("GuiObject") and element:GetAttribute("SkinId") == id then
			local x, y = element.Position.X, element.Position.Y
			local moved = element.AnchorPoint ~= Vector2.new(0.5, 1) or x ~= UDim.new(0.5, 0) or y.Scale ~= 1
			return if moved then element else nil
		end
	end
	return nil
end

-- bottom middle, as low as it goes without covering anything that is actually on screen
local function place()
	local moved = designed()
	if moved then
		frame.AnchorPoint, frame.Position = moved.AnchorPoint, moved.Position
		return
	end
	local screenBottom = gui.AbsolutePosition.Y + gui.AbsoluteSize.Y
	local at, size = frame.AbsolutePosition, frame.AbsoluteSize
	if size.X <= 0 then
		return -- not laid out yet
	end
	local bottom = Space.above(Space.panels(gui), at.X, at.X + size.X, screenBottom - 16, size.Y, 8)
	frame.Position = UDim2.new(0.5, 0, 1, bottom - screenBottom)
end

-- 13400 -> "13.4k", 820 -> "820"
local function short(n: number): string
	if n >= 1000 then
		return string.format("%.1fk", n / 1000)
	end
	return tostring(math.floor(n + 0.5))
end

-- Thrust now and at full throttle across every propeller and jet, and how much of that full
-- thrust pushes up (the part that can fight gravity).
local function thrustTotals(ctx)
	local now, max, up = 0, 0, 0
	for _, kind in { "propeller", "jet" } do
		for _, part in ctx.scan.modules[kind] do
			local direction = Propeller.direction(part, ctx.forward, ctx.up)
			if direction then
				local thrust = part:GetAttribute("Thrust") or 0
				max += thrust
				up += thrust * math.max(direction.Y, 0)
				local force = part:FindFirstChild("Force")
				if force and force:IsA("VectorForce") then
					now += force.Force.Magnitude
				end
			end
		end
	end
	return now, max, up
end

function HUD.update(ctx)
	if not gui then
		build()
	end
	if os.clock() - placedAt > 0.2 then
		placedAt = os.clock()
		place()
	end
	gui.Enabled = not hidden
	speedLabel.Text = `{math.floor(ctx.speed + 0.5)} studs/s`

	local modules = ctx.scan.modules
	local pushers = #modules.propeller + #modules.jet

	local parts = { ctx.vehicle:GetAttribute("Drivetrain") }
	table.insert(parts, if ctx.gearIndex > 0 then `gear {ctx.gearIndex}` else "direct drive")
	table.insert(parts, `{ctx.groundedWheels}/{ctx.wheelCount} wheels`)
	if ctx.boostEnergy then
		table.insert(parts, `boost {math.floor(ctx.boostEnergy * 100)}%`)
	end
	if #modules.wing + pushers > 0 then
		table.insert(parts, `alt {math.floor(ctx.body.Position.Y)}`)
	end
	infoLabel.Text = table.concat(parts, "  ·  ")

	if pushers == 0 then
		flightLabel.Visible = false
		frame.Size = UDim2.fromOffset(420, HEIGHT_BASIC)
		return
	end

	local weight = ctx.mass * workspace.Gravity
	local now, max, up = thrustTotals(ctx)
	local flight = { `throttle {math.floor(ctx.thrustLevel * 100 + 0.5)}%`, `mass {short(ctx.mass)}` }
	local color = NEUTRAL
	if up > 0 and weight > 0 then
		local lift = up / weight
		if lift >= 1 then
			table.insert(flight, `lift {math.floor(lift * 100 + 0.5)}% (hover at {math.ceil(100 / lift)}%)`)
		else
			table.insert(flight, `lift {math.floor(lift * 100 + 0.5)}% of weight`)
		end
		color = if lift >= 1 then CAN_HOVER else CANT_HOVER
	elseif max > 0 then
		table.insert(flight, "no upward thrust")
	else
		table.insert(flight, "axle points sideways")
	end
	table.insert(flight, `thrust {short(now)}/{short(max)}`)
	table.insert(flight, `v/s {math.floor(ctx.velocity.Y + 0.5)}`)

	flightLabel.Text = table.concat(flight, "  ·  ")
	flightLabel.TextColor3 = color
	flightLabel.Visible = true
	frame.Size = UDim2.fromOffset(420, HEIGHT_FLIGHT)
end

function HUD.hide()
	if gui then
		gui.Enabled = false
	end
end

-- The Settings menu's switch: false keeps the readout off even while driving
function HUD.setVisible(visible: boolean)
	hidden = not visible
	if hidden and gui then
		gui.Enabled = false
	end
end

return HUD