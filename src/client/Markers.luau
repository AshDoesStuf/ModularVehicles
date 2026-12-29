--[[
	Markers
	Little floating tags over parts while building, updated live:
	  wheels:  D = driven, S = steers, "-" = just a free-rolling wheel
	  joints:  the group a hinge, motor or piston is in ("G3"), in that group's colour
	  propellers and jets: a 3D arrow showing which way they push the vehicle (none if the axle
	           points sideways, since then it makes no thrust)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local Propeller = require(script.Parent.Behaviors.Propeller)
local Thruster = require(script.Parent.Behaviors.Thruster)

local JointPreview = require(script.Parent.JointPreview)

local Markers = {}

local previews: { [BasePart]: { key: string, list: { Instance } } } = {}

-- Movement guides on placed joints and seats while building
local function syncPreviews(vehicle: Model?, building: boolean)
	local seen: { [BasePart]: boolean } = {}
	if vehicle and building then
		for _, part in vehicle:GetChildren() do
			local itemId = part:GetAttribute("ItemId")
			if not part:IsA("BasePart") or not itemId then
				continue
			end
			seen[part] = true
			-- redraw when a limit is changed in the Properties tab
			local key = `{part:GetAttribute("MinAngle")} {part:GetAttribute("MaxAngle")} {part:GetAttribute("MinTravel")} {part:GetAttribute("MaxTravel")} {part:GetAttribute("Stroke")}`
			local entry = previews[part]
			if not entry or entry.key ~= key then
				for _, item in if entry then entry.list else {} do
					item:Destroy()
				end
				previews[part] = {
					key = key,
					list = JointPreview.draw(part, itemId, Players.LocalPlayer:WaitForChild("PlayerGui"), false),
				}
			end
		end
	end
	for part, entry in previews do
		if not seen[part] then
			for _, item in entry.list do
				item:Destroy()
			end
			previews[part] = nil
		end
	end
end

local active: { [BasePart]: { gui: BillboardGui, label: TextLabel } } = {}
local arrows: { [BasePart]: { shaft: Part, head: { Part } } } = {}

local DRIVEN_COLOR = Color3.fromRGB(90, 220, 130)
local IDLE_COLOR = Color3.fromRGB(200, 205, 215)
local ARROW_COLOR = Color3.fromRGB(80, 230, 255)

local JOINT_KINDS = { hinge = true, motor = true, piston = true, ram = true }
local THRUST_KINDS = { propeller = true, jet = true }

local ARROW_LENGTH = 4
local ARROW_THICKNESS = 0.25
local HEAD_LENGTH = 1.2
local HEAD_ANGLE = math.rad(35)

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

local function arrowPart(length: number): Part
	local p = Instance.new("Part")
	p.Name = "ThrustArrow"
	p.Size = Vector3.new(ARROW_THICKNESS, ARROW_THICKNESS, length)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = ARROW_COLOR
	p.Parent = workspace.CurrentCamera -- client only, never part of the vehicle
	return p
end

local function destroyArrow(part: BasePart)
	local arrow = arrows[part]
	if arrow then
		arrow.shaft:Destroy()
		for _, p in arrow.head do
			p:Destroy()
		end
		arrows[part] = nil
	end
end

-- a shaft from the propeller's centre plus four short rods swept back from the tip
local function updateArrow(part: BasePart, direction: Vector3?)
	if not direction then
		destroyArrow(part)
		return
	end
	local arrow = arrows[part]
	if not arrow then
		local head = {}
		for i = 1, 4 do
			head[i] = arrowPart(HEAD_LENGTH)
		end
		arrow = { shaft = arrowPart(ARROW_LENGTH), head = head }
		arrows[part] = arrow
	end

	-- look direction (-Z) of `base` is the thrust direction
	local base = CFrame.lookAt(part.Position, part.Position + direction)
	arrow.shaft.CFrame = base * CFrame.new(0, 0, -ARROW_LENGTH / 2)
	local tip = base * CFrame.new(0, 0, -ARROW_LENGTH)
	local sweeps = {
		CFrame.Angles(0, HEAD_ANGLE, 0),
		CFrame.Angles(0, -HEAD_ANGLE, 0),
		CFrame.Angles(HEAD_ANGLE, 0, 0),
		CFrame.Angles(-HEAD_ANGLE, 0, 0),
	}
	for i, sweep in sweeps do
		-- from the tip, back along +Z, swung out by the sweep angle
		arrow.head[i].CFrame = tip * sweep * CFrame.new(0, 0, HEAD_LENGTH / 2)
	end
end

-- Call every frame. Pass show = false (or no vehicle) to clear everything.
function Markers.sync(vehicle: Model?, show: boolean)
	syncPreviews(vehicle, show)
	for part, marker in active do
		if not show or not vehicle or not part:IsDescendantOf(vehicle) then
			marker.gui:Destroy()
			active[part] = nil
		end
	end
	for part in arrows do
		if not show or not vehicle or not part:IsDescendantOf(vehicle) then
			destroyArrow(part)
		end
	end
	if not show or not vehicle then
		return
	end

	local body = vehicle.PrimaryPart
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
		elseif kind == "thruster" and child:IsA("BasePart") then
			-- its key slot in that slot's colour ("T2"), and an arrow for the way it pushes
			if not active[child] then
				create(child, 2)
			end
			local control = child:GetAttribute("Control") or 1
			local label = active[child].label
			label.Text = `T{control}`
			label.TextColor3 = Config.Channels.Colors[control] or IDLE_COLOR
			updateArrow(child, Thruster.direction(child))
		elseif THRUST_KINDS[kind] and body and child:IsA("BasePart") then
			-- the core's -Z is the nose, the same direction the drive code treats as forward
			local cframe = body.CFrame
			updateArrow(child, Propeller.direction(child, cframe.LookVector, cframe.UpVector))
		end
	end
end

return Markers