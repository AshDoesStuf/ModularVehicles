--[[
	ComputerPanel
	A read-only box on the left of the screen while you drive a vehicle with a Computer: each
	program's show() values, its latest print() lines and any error.

	  ComputerPanel.update(report)   -- every frame; report = Computer.report (nil hides the panel)
	  ComputerPanel.hide()
]]

local Players = game:GetService("Players")

local ComputerPanel = {}

local gui: ScreenGui?
local label: TextLabel

local function build()
	local screen = Instance.new("ScreenGui")
	screen.Name = "VehicleComputer"
	screen.ResetOnSpawn = false
	screen.Enabled = false
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = screen

	label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0, 0.5)
	label.Position = UDim2.new(0, 12, 0.4, 0)
	label.Size = UDim2.fromOffset(280, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	label.BackgroundTransparency = 0.25
	label.BorderSizePixel = 0
	label.Font = Enum.Font.Code
	label.TextSize = 13
	label.TextColor3 = Color3.fromRGB(200, 230, 210)
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Parent = screen
	Instance.new("UICorner", label).CornerRadius = UDim.new(0, 8)
	local padding = Instance.new("UIPadding", label)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
end

local driven = nil -- the report of the vehicle you are driving
local drones = {} -- reports of your launched drones, in launch order

local function render()
	local reports = {}
	if driven then
		table.insert(reports, { report = driven, prefix = "" })
	end
	for index, report in drones do
		table.insert(reports, { report = report, prefix = `Drone {index} - ` })
	end
	if #reports == 0 then
		if gui then
			gui.Enabled = false
		end
		return
	end
	if not gui then
		build()
	end

	local text = {}
	for _, entry in reports do
	local report = entry.report
	for _, unit in report.units do
		local state = if report.paused
			then "paused"
			elseif not unit.enabled then "off"
			elseif unit.empty then "no program"
			elseif unit.error then "error"
			else "running"
		table.insert(text, `{entry.prefix}{unit.title}: {state}`)
		if unit.error then
			table.insert(text, unit.error)
		end
		for _, name in unit.order do
			table.insert(text, `  {name}: {unit.shows[name]}`)
		end
		for _, line in unit.lines do
			table.insert(text, `> {line}`)
		end
	end
	end
	label.Text = table.concat(text, "\n");
	(gui :: ScreenGui).Enabled = true
end

function ComputerPanel.update(report)
	driven = report
	render()
end

-- Drones keep showing when you aren't driving anything
function ComputerPanel.setDrones(reports)
	drones = reports
	render()
end

function ComputerPanel.hide()
	driven = nil
	render()
end

return ComputerPanel
