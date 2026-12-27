--[[
	HUD
	A small readout shown while driving:
	  line 1  speed
	  line 2  drivetrain, gear, wheels on the ground, boost, and altitude if the vehicle flies
	  line 3  (only with propellers or jets) their throttle level (W up, S down, holds), mass, "lift"
	          (the upward push at full throttle as a share of the vehicle's weight; 100% or more
	          means it can hover, and the hover throttle is shown), thrust now / at full, and
	          vertical speed.

	Your own design: put a ScreenGui called "VehicleHUD" in StarterGui with a TextLabel called
	"Speed" inside it, plus optional TextLabels "Info" and "Flight". They can sit anywhere inside,
	at any depth. This script then only fills in the text (and tints Flight green / orange for
	whether it can hover); position, size and looks are yours. Without it, the built-in HUD is made.
]]

local Players = game:GetService("Players")

local Propeller = require(script.Parent.Behaviors.Propeller)
local Hints = require(script.Parent.Hints)

local HUD = {}

local gui: ScreenGui?
local frame: Frame? -- only the built-in HUD; nil when using your design
local speedLabel: TextLabel
local infoLabel: TextLabel?
local flightLabel: TextLabel?
local neutral: Color3
local hidden = false -- switched off in the Settings menu

local CAN_HOVER = Color3.fromRGB(90, 220, 130)
local CANT_HOVER = Color3.fromRGB(255, 170, 80)
local NEUTRAL = Color3.fromRGB(180, 190, 205)

local HEIGHT_BASIC = 78
local HEIGHT_FLIGHT = 100

-- use the designed HUD from StarterGui, if there is one
local function adopt(playerGui: Instance): boolean
	local design = playerGui:FindFirstChild("VehicleHUD")
	if not design or not design:IsA("ScreenGui") then
		return false
	end
	local function label(name: string): TextLabel?
		local found = design:FindFirstChild(name, true)
		return if found and found:IsA("TextLabel") then found else nil
	end
	local speed = label("Speed")
	if not speed then
		warn("VehicleHUD needs a TextLabel called Speed; using the built-in HUD instead")
		design.Enabled = false
		return false
	end
	gui, frame = design, nil
	design.ResetOnSpawn = false
	speedLabel, infoLabel, flightLabel = speed, label("Info"), label("Flight")
	neutral = if flightLabel then flightLabel.TextColor3 else NEUTRAL
	return true
end

local function build()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	if adopt(playerGui) then
		return
	end
	neutral = NEUTRAL
	gui = Instance.new("ScreenGui")
	gui.Name = "VehicleHUD"
	gui.ResetOnSpawn = false
	gui.Enabled = false

	local panel = Instance.new("Frame")
	frame = panel
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -64) -- sits above the control hints (see Hints): their 16 margin + 40 bar + 8 gap
	panel.Size = UDim2.fromOffset(420, HEIGHT_BASIC)
	panel.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	panel.BackgroundTransparency = 0.25
	panel.BorderSizePixel = 0
	panel.Parent = gui
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 10)

	speedLabel = Instance.new("TextLabel")
	speedLabel.Name = "Speed"
	speedLabel.BackgroundTransparency = 1
	speedLabel.Size = UDim2.new(1, 0, 0, 44)
	speedLabel.Position = UDim2.fromOffset(0, 4)
	speedLabel.Font = Enum.Font.GothamBold
	speedLabel.TextSize = 34
	speedLabel.TextColor3 = Color3.new(1, 1, 1)
	speedLabel.Parent = panel

	local info = Instance.new("TextLabel")
	infoLabel = info
	info.Name = "Info"
	info.BackgroundTransparency = 1
	info.Size = UDim2.new(1, 0, 0, 22)
	info.Position = UDim2.fromOffset(0, 50)
	info.Font = Enum.Font.Gotham
	info.TextSize = 13
	info.TextColor3 = NEUTRAL
	info.Parent = panel

	local flight = Instance.new("TextLabel")
	flightLabel = flight
	flight.Name = "Flight"
	flight.BackgroundTransparency = 1
	flight.Size = UDim2.new(1, 0, 0, 22)
	flight.Position = UDim2.fromOffset(0, 72)
	flight.Font = Enum.Font.GothamMedium
	flight.TextSize = 13
	flight.TextColor3 = NEUTRAL
	flight.Visible = false
	flight.Parent = panel
	gui.Parent = playerGui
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
	if not gui or not gui.Parent then -- first time, or the game replaced it
		build()
	end
	local screen = gui :: ScreenGui
	-- stay above the hint bar, which gets taller when it wraps (16 margin + the bar + 8 gap)
	if frame then
		frame.Position = UDim2.new(0.5, 0, 1, -(16 + math.max(Hints.middleHeight(), 40) + 8))
	end
	screen.Enabled = not hidden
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
	if infoLabel then
		infoLabel.Text = table.concat(parts, "  ·  ")
	end

	if pushers == 0 or not flightLabel then
		if flightLabel then
			flightLabel.Visible = false
		end
		if frame then
			frame.Size = UDim2.fromOffset(420, HEIGHT_BASIC)
		end
		return
	end

	local weight = ctx.mass * workspace.Gravity
	local now, max, up = thrustTotals(ctx)
	local flight = { `throttle {math.floor(ctx.thrustLevel * 100 + 0.5)}%`, `mass {short(ctx.mass)}` }
	local color = neutral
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
	if frame then
		frame.Size = UDim2.fromOffset(420, HEIGHT_FLIGHT)
	end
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

-- a design copied in from StarterGui starts switched on: keep it off until driving
task.spawn(function()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local function hide(child: Instance)
		if child.Name == "VehicleHUD" and child:IsA("ScreenGui") and child ~= gui then
			child.Enabled = false
		end
	end
	playerGui.ChildAdded:Connect(hide)
	for _, child in playerGui:GetChildren() do
		hide(child)
	end
end)

return HUD