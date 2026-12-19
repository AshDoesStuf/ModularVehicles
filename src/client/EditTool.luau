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
	  EditTool.nudge(direction)       move the selected part one cell ("left"|"right"|"away"|"toward"|"up"|"down")
	  EditTool.setMode(mode)          which drag handles show: "move" (arrows) or "resize" (blocks only)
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
local moveHandles: Handles
local mode = "move" -- which drag handles show: "move" | "resize"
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

-- the move drag in progress
local moveAxis: string? = nil
local moveSign = 1
local moveStart = 0 -- the part's centre along the axis when the drag began (core space)
local moveSent = 0
local moveDistance = 0
local moveLastSend = 0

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

local function centreOf(part: BasePart, axis: string): number
	local vehicle = myVehicle()
	if not vehicle then
		return 0
	end
	local centre = Grid.measure(vehicle.PrimaryPart.CFrame, part)
	return centre[axis]
end

local function moveTarget(distance: number): number
	local grid = Config.Build.Grid
	return moveStart + moveSign * math.round(distance / grid) * grid
end

local function sendMove(target: number)
	if current and moveAxis then
		moveLastSend = os.clock()
		moveSent = target
		Remotes.EditBlock:FireServer("dragto", current, mirrorOn(), moveAxis, target)
	end
end

-- Resize cubes only for blocks in resize mode; otherwise the move arrows
local function applyMode()
	if not moveHandles then
		return
	end
	local showResize = current ~= nil and mode == "resize" and current:GetAttribute("Kind") == "block"
	handles.Visible = showResize
	moveHandles.Visible = current ~= nil and not showResize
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

	moveHandles = Instance.new("Handles")
	moveHandles.Name = "MoveHandles"
	moveHandles.Style = Enum.HandlesStyle.Movement
	moveHandles.Color3 = Color3.fromRGB(240, 170, 60)
	moveHandles.Visible = false
	moveHandles.Parent = gui

	moveHandles.MouseEnter:Connect(function()
		hovering = true
	end)
	moveHandles.MouseLeave:Connect(function()
		hovering = false
	end)

	moveHandles.MouseButton1Down:Connect(function(face: Enum.NormalId)
		if not current then
			return
		end
		local axis, sign = faceAxis(current, face)
		if not axis then
			return
		end
		moveAxis, moveSign = axis, sign
		moveStart = centreOf(current, axis)
		moveSent = moveStart
		moveDistance = 0
	end)

	moveHandles.MouseDrag:Connect(function(_face: Enum.NormalId, distance: number)
		if not moveAxis then
			return
		end
		moveDistance = distance
		local target = moveTarget(distance)
		if target ~= moveSent and os.clock() - moveLastSend >= SEND_INTERVAL then
			sendMove(target)
		end
	end)

	moveHandles.MouseButton1Up:Connect(function(_face: Enum.NormalId)
		if moveAxis then
			local target = moveTarget(moveDistance)
			if target ~= moveSent then
				sendMove(target)
			end
		end
		moveAxis = nil
	end)
end

function EditTool.select(part: BasePart)
	current = part
	outline.Adornee = part
	outline.Enabled = true
	handles.Adornee = part
	moveHandles.Adornee = part
	dragAxis, moveAxis = nil, nil
	applyMode()
end

function EditTool.clear()
	current = nil
	dragAxis, moveAxis = nil, nil
	hovering = false
	if outline then
		outline.Adornee = nil
		outline.Enabled = false
		handles.Adornee = nil
		handles.Visible = false
		moveHandles.Adornee = nil
		moveHandles.Visible = false
	end
end

function EditTool.setMode(newMode: string)
	if newMode ~= "move" and newMode ~= "resize" then
		return
	end
	mode = newMode
	hovering = false
	dragAxis, moveAxis = nil, nil
	applyMode()
end

function EditTool.mode(): string
	return mode
end

function EditTool.selected(): BasePart?
	if current and not current:IsDescendantOf(workspace) then
		EditTool.clear()
	end
	return current
end

function EditTool.isHovering(): boolean
	return hovering or dragAxis ~= nil or moveAxis ~= nil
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

-- Moves the selected part one grid cell. direction: "left" | "right" | "away" | "toward" | "up" | "down",
-- relative to the camera, snapped to whichever vehicle axis that is closest to.
function EditTool.nudge(direction: string)
	local part = EditTool.selected()
	local vehicle = myVehicle()
	if not part or not vehicle then
		return
	end

	local world
	if direction == "up" then
		world = Vector3.yAxis
	elseif direction == "down" then
		world = -Vector3.yAxis
	else
		local camera = workspace.CurrentCamera.CFrame
		local look = Vector3.new(camera.LookVector.X, 0, camera.LookVector.Z)
		if look.Magnitude < 0.05 then
			look = Vector3.new(camera.UpVector.X, 0, camera.UpVector.Z) -- looking straight down
		end
		look = look.Unit
		local right = Vector3.new(-look.Z, 0, look.X)
		world = if direction == "away" then look
			elseif direction == "toward" then -look
			elseif direction == "right" then right
			else -right
	end

	local axis, unit = Grid.dominant(vehicle.PrimaryPart.CFrame:VectorToObjectSpace(world))
	Remotes.EditBlock:FireServer("move", part, mirrorOn(), axis, unit[axis])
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