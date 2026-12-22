--[[
	RemoveTool
	The mouse side of the Remove tool. The part under the cursor is outlined in red (with its mirror
	twins), and dragging draws a box: every part whose centre is inside it is outlined, and removed
	when the button is let go. A box reaches right through the vehicle, so parts behind the ones you
	can see are picked up too (the outlines show through).

	  RemoveTool.init(gui, getMirror)   gui = BuildUI's ScreenGui; getMirror returns false or a plane
	  RemoveTool.begin(vehicle)         left button down
	  RemoveTool.update(vehicle, aim)   every frame while the tool is active
	  RemoveTool.finish() -> "click"?   left button up: "click" if the mouse barely moved, so the
	                                    caller does a normal single removal; a box is sent from here
	  RemoveTool.cancel()               drop the box without removing anything
	  RemoveTool.clear()                tool or build mode left
	  RemoveTool.count()                parts in the box, or nil when not dragging a box
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Mirror = require(Shared.Mirror)
local Remotes = require(Shared.Remotes)

local RemoveTool = {}

local DRAG_START = 6 -- pixels the mouse has to move before a press counts as a drag
local COLOR = Color3.fromRGB(240, 90, 80)

local getMirror: () -> any
local folder: Folder
local box: Frame
local outlines: { SelectionBox } = {}
local used = 0

local dragVehicle: Model? = nil -- set while the button is held
local start = Vector2.zero
local boxed = false -- moved far enough to be a box
local selected: { BasePart } = {}
local twinCache: { [BasePart]: { BasePart } } = {}
local cachedPlane: any = nil

function RemoveTool.init(gui: ScreenGui, mirrorGetter: () -> any)
	getMirror = mirrorGetter

	folder = Instance.new("Folder")
	folder.Name = "RemoveOutlines"
	folder.Parent = gui

	-- its own ScreenGui: the box is in the same pixels as GetMouseLocation, which counts the top bar
	local screen = Instance.new("ScreenGui")
	screen.Name = "VehicleRemoveBox"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	box = Instance.new("Frame")
	box.BackgroundColor3 = COLOR
	box.BackgroundTransparency = 0.85
	box.BorderSizePixel = 0
	box.Visible = false
	box.Parent = screen
	local stroke = Instance.new("UIStroke", box)
	stroke.Color = COLOR
end

-- The part a click on `part` would remove, or nil if it can't be removed this way
local function removable(part: Instance): BasePart?
	if not part:IsA("BasePart") then
		return nil
	end
	if part:GetAttribute("Kind") == "hingehead" then
		local link = part:FindFirstChild("Base")
		local base = link and link:IsA("ObjectValue") and link.Value
		if not base or not base:IsA("BasePart") then
			return nil
		end
		part = base
	end
	local uid = part:GetAttribute("Uid")
	local kind = part:GetAttribute("Kind")
	if not uid or uid == 0 or kind == "body" or (kind == "seat" and uid == 1) then
		return nil
	end
	return part :: BasePart
end

local function outline(part: BasePart)
	used += 1
	local item = outlines[used]
	if not item then
		item = Instance.new("SelectionBox")
		item.Color3 = COLOR
		item.SurfaceColor3 = COLOR
		item.SurfaceTransparency = 0.75
		item.LineThickness = 0.05
		item.Parent = folder
		outlines[used] = item
	end
	item.Adornee = part
end

local function twinsOf(vehicle: Model, part: BasePart): { BasePart }
	local list = twinCache[part]
	if not list then
		list = {}
		for _, twin in Mirror.twins(vehicle, part, getMirror() or nil, true) do
			table.insert(list, twin.part)
		end
		twinCache[part] = list
	end
	return list
end

-- Outlines `parts` and their twins, each once
local function show(vehicle: Model, parts: { BasePart })
	used = 0
	local done = {}
	local function add(part: BasePart)
		if not done[part] then
			done[part] = true
			outline(part)
		end
	end
	for _, part in parts do
		add(part)
		for _, twin in twinsOf(vehicle, part) do
			add(twin)
		end
	end
	for index = used + 1, #outlines do
		outlines[index].Adornee = nil
	end
end

local function hideOutlines()
	for _, item in outlines do
		item.Adornee = nil
	end
end

local function inBox(vehicle: Model, a: Vector2, b: Vector2): { BasePart }
	local camera = workspace.CurrentCamera
	local low, high = a:Min(b), a:Max(b)
	local list, seen = {}, {}
	for _, child in vehicle:GetChildren() do
		local part = removable(child)
		if part and not seen[part] then
			local point, inFront = camera:WorldToViewportPoint((child :: BasePart).Position)
			if inFront and point.X >= low.X and point.X <= high.X and point.Y >= low.Y and point.Y <= high.Y then
				seen[part] = true
				table.insert(list, part)
			end
		end
	end
	return list
end

function RemoveTool.begin(vehicle: Model)
	dragVehicle = vehicle
	start = UserInputService:GetMouseLocation()
	boxed = false
	selected = {}
	twinCache = {}
end

function RemoveTool.update(vehicle: Model, aim: (Model) -> RaycastResult?)
	-- the twins depend on the mirror setting, and on the parts as they are now
	local plane = getMirror()
	if plane ~= cachedPlane or not dragVehicle then
		cachedPlane = plane
		twinCache = {}
	end

	if dragVehicle and dragVehicle ~= vehicle then
		RemoveTool.cancel()
	end
	if dragVehicle then
		local mouse = UserInputService:GetMouseLocation()
		boxed = boxed or (mouse - start).Magnitude >= DRAG_START
		if boxed then
			local low, high = start:Min(mouse), start:Max(mouse)
			box.Position = UDim2.fromOffset(low.X, low.Y)
			box.Size = UDim2.fromOffset(high.X - low.X, high.Y - low.Y)
			box.Visible = true
			selected = inBox(vehicle, start, mouse)
			show(vehicle, selected)
			return
		end
	end

	local hit = aim(vehicle)
	local part = hit and removable(hit.Instance)
	show(vehicle, if part then { part } else {})
end

function RemoveTool.count(): number?
	return if dragVehicle and boxed then #selected else nil
end

function RemoveTool.cancel()
	dragVehicle = nil
	boxed = false
	selected = {}
	if box then
		box.Visible = false
	end
	hideOutlines()
end

function RemoveTool.finish(): string?
	if not dragVehicle then
		return nil
	end
	local wasBox, parts = boxed, selected
	RemoveTool.cancel()
	if not wasBox then
		return "click"
	end
	if #parts > 0 then
		Remotes.RemoveMany:FireServer(parts, getMirror())
	end
	return nil
end

function RemoveTool.clear()
	RemoveTool.cancel()
end

return RemoveTool
