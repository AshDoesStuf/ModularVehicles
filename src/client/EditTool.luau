--[[
	EditTool
	Client side of block editing: keeps track of the selected block, draws its outline and the
	drag handles on its faces, and sends edits to the server. The server decides whether an edit
	is legal; this module only asks.

	  EditTool.init(gui, getMirror)   gui = BuildUI's ScreenGui (handles live there); getMirror returns
	                                  false, or the plane edits are mirrored across (see Mirror)
	  EditTool.select(part) / .clear() / .selected()
	  EditTool.add(parts, toggle)     add to the selection (toggle: a selected part is dropped instead).
	                                  A selection of several parts can only be moved
	  EditTool.grab(part)             true if `part` is selected; it becomes the one being dragged
	  EditTool.count()                how many parts are selected
	  EditTool.rotate(axis, degrees?) turn around a core axis ("X" | "Y" | "Z"), by one snap step if not given
	  EditTool.angleStep() / .cycleAngleStep()  rotate snapping, in degrees
	  EditTool.scale(factor)          2 or 0.5
	  EditTool.isHovering()           true while the cursor is over a handle
	  EditTool.nudge(direction)       move the selected part one cell ("left"|"right"|"away"|"toward"|"up"|"down")
	  EditTool.setMode(mode) / .mode()  which block handles show: "resize" (cubes) or "rotate" (rings)
	  EditTool.beginDrag(hit) / .endDrag() / .update()
	                                  mouse move: grab the selected part and drag it. The face you grab
	                                  decides the plane it slides in (top face = flat, side face = up / down)
	  EditTool.describe()             "2x2x4" for the status line, or nil

	Everything is mouse driven: drag the part to move it (always). The mode picks the other
	handle: cubes to resize it (square blocks only), or rings to turn it (any part). They are never shown together.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Catalog = require(Shared.Catalog)
local Shapes = require(Shared.Shapes)
local GridState = require(script.Parent.GridState)
local Remotes = require(Shared.Remotes)

local EditTool = {}

local SEND_INTERVAL = 0.1 -- seconds between resize messages while dragging

local player = Players.LocalPlayer
local getMirror: () -> any -- false, or the plane to mirror edits across (see Mirror)
local handles: Handles
local arcs: ArcHandles
local mode = "resize" -- which block handles show: "resize" | "rotate"
local outline: Highlight
local current: BasePart? = nil
local extras: { BasePart } = {} -- the rest of a multi-part selection
local extraBoxes: { SelectionBox } = {}
local boxFolder: Folder

-- the drag in progress
local dragAxis: string? = nil
local dragSign = 1
local dragStart = 0
local dragSent = 0
local lastSendTime = 0
local dragDistance = 0
local hovering = false

-- the ring (rotate) drag in progress
local arcAxis: string? = nil -- core axis being turned about
local arcSteps = 0 -- snap steps the cursor is currently at
local arcSent = 0 -- snap steps already asked for
local arcLastSend = 0
local angleStep = Config.Build.AngleDefault
local pivot: Part -- invisible, square to the vehicle: the rings sit on it so they are always its X / Y / Z

-- the part drag (move) in progress
local bodyAxis: string? = nil -- core axis the grabbed face points along: the part slides in the other two
local bodyNormal = Vector3.zero -- that axis in world space
local bodyStartPoint = Vector3.zero -- where on the part it was grabbed
local bodyStartCentre = Vector3.zero -- the part's centre when grabbed (core space)
local bodySent = { X = 0, Y = 0, Z = 0 } -- cells already asked for along each axis
local bodyLastSend = 0

local function myVehicle(): Model?
	for _, model in CollectionService:GetTagged(Config.Tags.Vehicle) do
		if model:GetAttribute("OwnerId") == player.UserId and model:GetAttribute("Active") == true and model.PrimaryPart then
			return model
		end
	end
	return nil
end

-- What an edit tells the server about mirroring: false, or the plane
local function mirrorOn(): any
	return if getMirror ~= nil then getMirror() else false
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

local FREE_STEP = 0.05 -- studs: how finely a drag moves while the grid is free

-- How far one "cell" of a drag is: the grid size, or a fine step when the grid is free
local function stepOf(snap): number
	return if snap.cell > 0 then snap.cell else FREE_STEP
end

-- The Stretch rules of an item whose length alone can change (the truss), else nil
local function stretchOf(part: BasePart?): any
	local def = part and Catalog.Items[part:GetAttribute("ItemId")]
	return def and def.Stretch
end

local FACES = {
	X = Faces.new(Enum.NormalId.Right, Enum.NormalId.Left),
	Y = Faces.new(Enum.NormalId.Top, Enum.NormalId.Bottom),
	Z = Faces.new(Enum.NormalId.Front, Enum.NormalId.Back),
}
local ALL_FACES = Faces.new(
	Enum.NormalId.Right, Enum.NormalId.Left, Enum.NormalId.Top,
	Enum.NormalId.Bottom, Enum.NormalId.Front, Enum.NormalId.Back
)

local function targetFor(distance: number): number
	local build = Config.Build
	local step = stepOf(GridState.snap())
	local stretch = stretchOf(current)
	if stretch then
		return Shapes.stretched(stretch, dragStart + distance)
	end
	local grown = dragStart + math.round(distance / step) * step
	return math.clamp(grown, build.MinBlockSize, build.MaxBlockSize)
end

local function sendResize(target: number)
	if current and dragAxis then
		lastSendTime = os.clock()
		dragSent = target
		Remotes.EditBlock:FireServer("resize", current, mirrorOn(), dragAxis, dragSign, target, GridState.snap())
	end
end

local AXES = { "X", "Y", "Z" }

-- Resize cubes only make sense on square blocks; rings work on any part. Only one set shows at a time
local function applyVisibility()
	if #extras > 0 then -- a selection only moves: no resize cubes or rings
		if handles then
			handles.Visible = false
			arcs.Visible = false
		end
		return
	end
	local vehicle = myVehicle()
	local canResize = current ~= nil
		and vehicle ~= nil
		and (current:GetAttribute("Kind") == "block" or stretchOf(current) ~= nil)
		and Grid.isAligned(vehicle.PrimaryPart.CFrame, current.CFrame)
	if handles then
		handles.Visible = canResize and mode == "resize"
		if current then
			handles.Faces = if stretchOf(current) then FACES[Shapes.longAxis(current.Size)] else ALL_FACES
		end
	end
	if arcs then
		arcs.Visible = current ~= nil and mode == "rotate"
	end
end

local function placePivot()
	local vehicle = myVehicle()
	if current and vehicle then
		local core = vehicle.PrimaryPart.CFrame
		local _, size = Grid.measure(core, current)
		pivot.Size = size
		pivot.CFrame = core.Rotation + current.Position
		pivot.Parent = workspace.CurrentCamera
		arcs.Adornee = pivot
	end
end

-- Sends whatever part of the ring drag hasn't been asked for yet
local function sendArc()
	if arcAxis and arcSteps ~= arcSent then
		local degrees = (arcSteps - arcSent) * angleStep
		degrees = math.fmod(degrees, 360)
		arcSent = arcSteps
		arcLastSend = os.clock()
		if degrees ~= 0 then
			EditTool.rotate(arcAxis, degrees)
		end
	end
end

-- One outline per extra selected part (the main one has the Highlight)
local function showExtras()
	for index, part in extras do
		local box = extraBoxes[index]
		if not box then
			box = Instance.new("SelectionBox")
			box.Color3 = Color3.fromRGB(70, 130, 220)
			box.SurfaceColor3 = box.Color3
			box.SurfaceTransparency = 0.8
			box.LineThickness = 0.06
			box.Parent = boxFolder
			extraBoxes[index] = box
		end
		box.Adornee = part
	end
	for index = #extras + 1, #extraBoxes do
		extraBoxes[index].Adornee = nil
	end
end

function EditTool.init(gui: ScreenGui, mirrorGetter: () -> any)
	getMirror = mirrorGetter

	boxFolder = Instance.new("Folder")
	boxFolder.Name = "EditSelection"
	boxFolder.Parent = gui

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

	arcs = Instance.new("ArcHandles")
	arcs.Name = "RotateRings"
	arcs.Color3 = Color3.fromRGB(90, 200, 120)
	arcs.Visible = false
	arcs.Parent = gui

	arcs.MouseEnter:Connect(function()
		hovering = true
	end)
	arcs.MouseLeave:Connect(function()
		hovering = false
	end)

	pivot = Instance.new("Part")
	pivot.Name = "RotatePivot"
	pivot.Anchored = true
	pivot.Transparency = 1
	pivot.CanCollide = false
	pivot.CanQuery = false
	pivot.CanTouch = false

	arcs.MouseButton1Down:Connect(function(axis: Enum.Axis)
		if current then
			arcAxis = axis.Name
			arcSteps, arcSent = 0, 0
		end
	end)

	arcs.MouseDrag:Connect(function(_axis: Enum.Axis, relativeAngle: number)
		if arcAxis then
			arcSteps = math.round(math.deg(relativeAngle) / angleStep)
		end
	end)

	arcs.MouseButton1Up:Connect(function()
		sendArc()
		arcAxis = nil
	end)
end

function EditTool.angleStep(): number
	return angleStep
end

function EditTool.cycleAngleStep(): number
	local steps = Config.Build.AngleSteps
	angleStep = steps[(table.find(steps, angleStep) or 0) % #steps + 1]
	arcAxis = nil
	return angleStep
end

function EditTool.select(part: BasePart)
	current = part
	table.clear(extras)
	showExtras()
	outline.Adornee = part
	outline.Enabled = true
	handles.Adornee = part
	dragAxis, arcAxis, bodyAxis = nil, nil, nil
	placePivot()
	applyVisibility()
end

function EditTool.clear()
	current = nil
	table.clear(extras)
	showExtras()
	dragAxis, arcAxis, bodyAxis = nil, nil, nil
	hovering = false
	if outline then
		outline.Adornee = nil
		outline.Enabled = false
		handles.Adornee = nil
		handles.Visible = false
		arcs.Adornee = nil
		arcs.Visible = false
		pivot.Parent = nil
	end
end

-- Makes `part` the main one of the selection (outline, drag anchor), keeping the rest
local function focus(part: BasePart)
	current = part
	outline.Adornee = part
	outline.Enabled = true
	handles.Adornee = part
	dragAxis, arcAxis, bodyAxis = nil, nil, nil
	placePivot()
	showExtras()
	applyVisibility()
end

function EditTool.add(parts: { BasePart }, toggle: boolean)
	for _, part in parts do
		local index = table.find(extras, part)
		if not current then
			focus(part)
		elseif part == current then
			if toggle then
				local nextPart = table.remove(extras)
				if nextPart then
					focus(nextPart)
				else
					EditTool.clear()
				end
			end
		elseif index then
			if toggle then
				table.remove(extras, index)
			end
		else
			table.insert(extras, part)
		end
	end
	showExtras()
	if current then
		applyVisibility()
	end
end

function EditTool.grab(part: BasePart): boolean
	if part == current then
		return true
	end
	local index = table.find(extras, part)
	if not index or not current then
		return false
	end
	extras[index] = current
	focus(part)
	return true
end

function EditTool.count(): number
	return if current then 1 + #extras else 0
end

function EditTool.setMode(newMode: string)
	if newMode ~= "resize" and newMode ~= "rotate" then
		return
	end
	mode = newMode
	hovering = false -- the handle under the cursor is about to disappear
	dragAxis, arcAxis = nil, nil
	applyVisibility()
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
	return hovering or dragAxis ~= nil or arcAxis ~= nil or bodyAxis ~= nil
end

-- Grab the selected part where `hit` landed on it. Call update() every frame while it is held.
function EditTool.beginDrag(hit: RaycastResult)
	local vehicle = myVehicle()
	if not current or not vehicle or hit.Instance ~= current then
		return
	end
	if (current:GetAttribute("Uid") or 0) <= 1 then
		return -- the core and seat stay put
	end
	local core = vehicle.PrimaryPart.CFrame
	local axis, unit = Grid.dominant(core:VectorToObjectSpace(hit.Normal))
	bodyAxis = axis
	bodyNormal = core:VectorToWorldSpace(unit)
	bodyStartPoint = hit.Position
	bodyStartCentre = Grid.measure(core, current)
	bodySent = { X = 0, Y = 0, Z = 0 }
	bodyLastSend = 0
end

function EditTool.endDrag()
	bodyAxis = nil
end

-- Per-frame work for the drags that are not driven by a handle's own events
function EditTool.update()
	local vehicle = myVehicle()
	if not current or not vehicle then
		return
	end
	local core = vehicle.PrimaryPart.CFrame

	-- drop selected parts that have since been removed
	for index = #extras, 1, -1 do
		if not extras[index]:IsDescendantOf(vehicle) then
			table.remove(extras, index)
			showExtras()
		end
	end

	applyVisibility() -- a turn can make a block square or tilted
	if not arcAxis then
		placePivot() -- held still while a ring is being dragged
	elseif os.clock() - arcLastSend >= SEND_INTERVAL then
		sendArc()
	end

	-- part: slide it in the plane of the face that was grabbed, a cell at a time
	if bodyAxis and os.clock() - bodyLastSend >= SEND_INTERVAL then
		local location = UserInputService:GetMouseLocation()
		local ray = workspace.CurrentCamera:ViewportPointToRay(location.X, location.Y)
		local facing = ray.Direction:Dot(bodyNormal)
		if math.abs(facing) < 0.05 then
			return -- looking along the plane: the cursor never meets it
		end
		local reach = (bodyStartPoint - ray.Origin):Dot(bodyNormal) / facing
		if reach < 0 then
			return
		end
		local moved = core:VectorToObjectSpace(ray.Origin + ray.Direction * reach - bodyStartPoint)
		local snap = GridState.snap()
		local grid = stepOf(snap)
		for _, axis in AXES do
			if axis ~= bodyAxis then
				local cells = math.round(moved[axis] / grid)
				if cells ~= bodySent[axis] then
					bodySent[axis] = cells
					bodyLastSend = os.clock()
					-- one axis per tick: the server limits how often a player can edit
					Remotes.EditBlock:FireServer("dragto", current, mirrorOn(), axis, bodyStartCentre[axis] + cells * grid, extras, snap)
					return
				end
			end
		end
	end
end

function EditTool.rotate(axis: string, degrees: number?)
	if current and #extras == 0 then
		Remotes.EditBlock:FireServer("rotate", current, mirrorOn(), axis, degrees or angleStep, false, GridState.snap())
	end
end

function EditTool.scale(factor: number)
	if current and #extras == 0 then
		Remotes.EditBlock:FireServer("scale", current, mirrorOn(), factor, false, false, GridState.snap())
	end
end

-- Moves the selected part one grid cell (the finest size when the grid is free). direction: "left" | "right" | "away" | "toward" | "up" | "down",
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
	Remotes.EditBlock:FireServer("move", part, mirrorOn(), axis, unit[axis], extras, GridState.snap())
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