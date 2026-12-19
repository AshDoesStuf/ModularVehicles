--[[
	HUD
	A small readout shown while driving: speed, drivetrain, wheels on the ground (and altitude
	if the vehicle has wings).
]]

local Players = game:GetService("Players")

local HUD = {}

local gui: ScreenGui?
local speedLabel: TextLabel
local infoLabel: TextLabel

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "VehicleHUD"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -64) -- sits above the control hints (see Hints): their 16 margin + 40 bar + 8 gap
	frame.Size = UDim2.fromOffset(360, 78)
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
	infoLabel.TextColor3 = Color3.fromRGB(180, 190, 205)
	infoLabel.Parent = frame
end

function HUD.update(ctx)
	if not gui then
		build()
	end
	gui.Enabled = true
	speedLabel.Text = `{math.floor(ctx.speed + 0.5)} studs/s`

	local parts = { ctx.vehicle:GetAttribute("Drivetrain") }
	table.insert(parts, if ctx.gearIndex > 0 then `gear {ctx.gearIndex}` else "direct drive")
	table.insert(parts, `{ctx.groundedWheels}/{ctx.wheelCount} wheels`)
	if ctx.boostEnergy then
		table.insert(parts, `boost {math.floor(ctx.boostEnergy * 100)}%`)
	end
	if #ctx.scan.modules.wing + #ctx.scan.modules.jet > 0 then
		table.insert(parts, `alt {math.floor(ctx.body.Position.Y)}`)
	end
	infoLabel.Text = table.concat(parts, "  ·  ")
end

function HUD.hide()
	if gui then
		gui.Enabled = false
	end
end

return HUD
