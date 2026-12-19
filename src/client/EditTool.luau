--[[
	EditTool
	Client side of block editing: keeps track of the selected block, draws its outline and the
	drag handles on its faces, and sends edits to the server. The server decides whether an edit
	is legal; this module only asks.

	  EditTool.init(gui, getMirror)   gui = BuildUI's ScreenGui (handles live there)
	  EditTool.select(part) / .clear() / .selected()
	  EditTool.rotate(axis)           quarter turn around a core axis ("X" | "Y" | "Z")
	  EditTool.scale(factor)          2 or 0.5
	  EditTool.isHovering()           true while the cursor is over a handle
	  EditTool.describe()             "2x2x4" for the status line, or nil
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Remotes = require(Shared.Remotes)

local EditTool = {}

local SEND_INTERVAL = 0.1 -- seconds between resize messages while dragging

local player = Players.LocalPlayer
local getMirror: () -> boolean
local handles: Handles
local outline: Highlight
local current: BasePart? = nil

-- the drag in progress
local dragAxis: string? = nil
local dragSign = 1
local dragStart = 0
local dragSent = 0
local lastSendTime = 0
local dragDistance = 0
local hovering = false

local function myVehicle(): Model?
	for _, model in CollectionService:GetTagged(Config.Tags.Vehicle) do
		if model:GetAttribute("OwnerId") == player.UserId and model.PrimaryPart then
			return model
		end
	end
	return nil
end

local function mirrorOn(): boolean
	return getMirror ~= nil and getMirror() == true
end

-- Which core axis and direction a handle face points along
local function faceAxis(part: BasePart, face: Enum.NormalId): (string?, number)
	local vehicle = myVehicle()
	if not vehicle then
		return nil, 1
	end
	local core = vehicle.PrimaryPart.CFrame
	local world = part.CFrame:VectorToWorldSpace(Vector3.fromNormalId(face))
	local axis, direction = Grid.dominant(core:VectorToObjectSpace(world))
	return axis, direction[axis]
end

local function extentOf(part: BasePart, axis: string): number
	local vehicle = myVehicle()
	if not vehicle then
		return 0
	end
	local _, size = Grid.measure(vehicle.PrimaryPart.CFrame, part)
	return size[axis]
end

local function targetFor(distance: number): number
	local build = Config.Build
	local grown = dragStart + math.round(distance / build.Grid) * build.Grid
	return math.clamp(grown, build.MinBlockSize, build.MaxBlockSize)
end

local function sendResize(target: number)
	if current and dragAxis then
		lastSendTime = os.clock()
		dragSent = target
		Remotes.EditBlock:FireServer("resize", current, mirrorOn(), dragAxis, dragSign, target)
	end
end

function EditTool.init(gui: ScreenGui, mirrorGetter: () -> boolean)
	getMirror = mirrorGetter

	outline = Instance.new("Highlight")
	outline.Name = "EditOutline"
	outline.FillTransparency = 0.8
	outline.FillColor = Color3.fromRGB(70, 130, 220)
	outline.OutlineColor = Color3.fromRGB(255, 255, 255)
	outline.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	outline.Enabled = false
	outline.Parent = gui

	handles = Instance.new("Handles")
	handles.Name = "EditHandles"
	handles.Style = Enum.HandlesStyle.Resize
	handles.Color3 = Color3.fromRGB(70, 130, 220)
	handles.Visible = false
	handles.Parent = gui

	handles.MouseEnter:Connect(function()
		hovering = true
	end)
	handles.MouseLeave:Connect(function()
		hovering = false
	end)

	handles.MouseButton1Down:Connect(function(face: Enum.NormalId)
		if not current then
			return
		end
		local axis, sign = faceAxis(current, face)
		if not axis then
			return
		end
		dragAxis, dragSign = axis, sign
		dragStart = extentOf(current, axis)
		dragSent = dragStart
		dragDistance = 0
	end)

	handles.MouseDrag:Connect(function(_face: Enum.NormalId, distance: number)
		if not dragAxis then
			return
		end
		dragDistance = distance
		local target = targetFor(distance)
		if target ~= dragSent and os.clock() - lastSendTime >= SEND_INTERVAL then
			sendResize(target)
		end
	end)

	handles.MouseButton1Up:Connect(function(_face: Enum.NormalId)
		-- the throttle may have swallowed the last step, so always finish on the final value
		if dragAxis then
			local target = targetFor(dragDistance)
			if target ~= dragSent then
				sendResize(target)
			end
		end
		dragAxis = nil
	end)
end

function EditTool.select(part: BasePart)
	current = part
	outline.Adornee = part
	outline.Enabled = true
	handles.Adornee = part
	handles.Visible = true
	dragAxis = nil
end

function EditTool.clear()
	current = nil
	dragAxis = nil
	hovering = false
	if outline then
		outline.Adornee = nil
		outline.Enabled = false
		handles.Adornee = nil
		handles.Visible = false
	end
end

function EditTool.selected(): BasePart?
	if current and not current:IsDescendantOf(workspace) then
		EditTool.clear()
	end
	return current
end

function EditTool.isHovering(): boolean
	return hovering or dragAxis ~= nil
end

function EditTool.rotate(axis: string)
	if current then
		Remotes.EditBlock:FireServer("rotate", current, mirrorOn(), axis)
	end
end

function EditTool.scale(factor: number)
	if current then
		Remotes.EditBlock:FireServer("scale", current, mirrorOn(), factor)
	end
end

function EditTool.describe(): string?
	local part = EditTool.selected()
	local vehicle = myVehicle()
	if not part or not vehicle then
		return nil
	end
	local _, size = Grid.measure(vehicle.PrimaryPart.CFrame, part)
	local function fmt(n: number): string
		return tostring(math.round(n * 100) / 100)
	end
	return `{fmt(size.X)}x{fmt(size.Y)}x{fmt(size.Z)}`
end

return EditTool