--[[
	Markers
	Little floating tags over parts while building, updated live:
	  wheels:  D = driven, S = steers, "-" = just a free-rolling wheel
	  joints:  the group a hinge, motor or piston is in ("G3"), in that group's colour
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local Markers = {}

local active: { [BasePart]: { gui: BillboardGui, label: TextLabel } } = {}

local DRIVEN_COLOR = Color3.fromRGB(90, 220, 130)
local IDLE_COLOR = Color3.fromRGB(200, 205, 215)

local JOINT_KINDS = { hinge = true, motor = true, piston = true }

local function create(part: BasePart, offset: number)
	local gui = Instance.new("BillboardGui")
	gui.Adornee = part
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(44, 22)
	gui.StudsOffset = Vector3.new(0, offset, 0)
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

	active[part] = { gui = gui, label = label }
end

-- Call every frame. Pass show = false (or no vehicle) to clear everything.
function Markers.sync(vehicle: Model?, show: boolean)
	for part, marker in active do
		if not show or not vehicle or not part:IsDescendantOf(vehicle) then
			marker.gui:Destroy()
			active[part] = nil
		end
	end
	if not show or not vehicle then
		return
	end

	for _, child in vehicle:GetChildren() do
		local kind = child:GetAttribute("Kind")
		if kind == "wheel" then
			if not active[child] then
				create(child, 2.6)
			end
			local driven = child:GetAttribute("Driven") == true
			local steers = child:GetAttribute("Steers") == true
			local label = active[child].label
			label.Text = if driven and steers then "D S" elseif driven then "D" elseif steers then "S" else "-"
			label.TextColor3 = if driven then DRIVEN_COLOR else IDLE_COLOR
		elseif JOINT_KINDS[kind] then
			if not active[child] then
				create(child, 3.2) -- clear of the head sitting on top of the base
			end
			local channel = child:GetAttribute("Channel") or 1
			local label = active[child].label
			label.Text = `G{channel}`
			label.TextColor3 = Config.Channels.Colors[channel] or IDLE_COLOR
		end
	end
end

return Markers
