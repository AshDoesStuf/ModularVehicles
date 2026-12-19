--[[
	Markers
	Little floating tags over each wheel while building, showing its drivetrain flags:
	  D = driven, S = steers, "-" = just a free-rolling wheel.
	They update live, so switching FWD/RWD/AWD or toggling a wheel is visible immediately.
]]

local Players = game:GetService("Players")

local Markers = {}

local active: { [BasePart]: { gui: BillboardGui, label: TextLabel } } = {}

local DRIVEN_COLOR = Color3.fromRGB(90, 220, 130)
local IDLE_COLOR = Color3.fromRGB(200, 205, 215)

local function create(wheel: BasePart)
	local gui = Instance.new("BillboardGui")
	gui.Adornee = wheel
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(44, 22)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	label.BackgroundTransparency = 0.2
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.TextSize = 14
	label.Parent = gui
	Instance.new("UICorner", label).CornerRadius = UDim.new(0, 6)

	active[wheel] = { gui = gui, label = label }
end

-- Call every frame. Pass show = false (or no vehicle) to clear everything.
function Markers.sync(vehicle: Model?, show: boolean)
	for wheel, marker in active do
		if not show or not vehicle or not wheel:IsDescendantOf(vehicle) then
			marker.gui:Destroy()
			active[wheel] = nil
		end
	end
	if not show or not vehicle then
		return
	end

	for _, child in vehicle:GetChildren() do
		if child:GetAttribute("Kind") == "wheel" then
			if not active[child] then
				create(child)
			end
			local driven = child:GetAttribute("Driven") == true
			local steers = child:GetAttribute("Steers") == true
			local label = active[child].label
			label.Text = if driven and steers then "D S" elseif driven then "D" elseif steers then "S" else "-"
			label.TextColor3 = if driven then DRIVEN_COLOR else IDLE_COLOR
		end
	end
end

return Markers
