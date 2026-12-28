--[[
	BuildUI
	The build palette. Pure view: it builds the buttons and reports clicks through the handlers
	table, and BuildController decides what they mean.

	handlers = {
	  onTool(toolKey), onState(stateId), onEditMode("resize"|"rotate"), onMirror(enabled),
	  onMirrorPlane(),  -- step to the next mirror plane
	  onMaterial(id), onPaint(hex?), onColourOnly(), onDrivetrain(mode), onTurn(), onDrive(), onDestroy(), onTransform(kind, sign),
	  onEdit(kind, value),  -- ("rotate", "X"|"Y"|"Z"), ("scale", 2|0.5) or ("nudge", "left"|"right"|"away"|"toward"|"up"|"down")
	}
	Tool keys: "item:<catalogId>", "remove", "edit", "move", "flag:Driven", "flag:Steers", "channel:<n>".
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Materials = require(Shared.Materials)
local Mirror = require(Shared.Mirror)

local Hints = require(script.Parent.Hints)
local PartInfo = require(script.Parent.PartInfo)
local PartPicker = require(script.Parent.PartPicker)
local Keybinds = require(script.Parent.Keybinds)

local BuildUI = {}
BuildUI.__index = BuildUI

local NORMAL = Color3.fromRGB(48, 52, 64)
local SELECTED = Color3.fromRGB(70, 130, 220)
local ACTION = Color3.fromRGB(60, 150, 100)
local DANGER = Color3.fromRGB(170, 60, 60)

local PANEL_WIDTH = 240
local PANEL_TOP = 0.04 -- as a share of the screen's height
local PANEL_TALLEST = 0.92 -- the same, with nothing below it
local PANEL_SHORTEST = 200 -- it scrolls, but the screen or the hints never squeeze it below this
local PANEL_PADDING = 8 -- inside the panel, on every side
local HINT_MARGIN = 16 + 8 -- under the hints, and between them and the panel

local STATES = {
	{ id = "build", label = "1  Build" },
	{ id = "edit", label = "2  Edit part" },
	{ id = "wheels", label = "3  Wheels" },
	{ id = "move", label = "4  Move vehicle" },
	{ id = "groups", label = "5  Groups" },
	{ id = "props", label = "6  Properties" },
}
local HINT = Color3.fromRGB(140, 148, 165)

function BuildUI.new(handlers)
	local self = setmetatable({}, BuildUI)
	self.toolButtons = {}
	self.driveButtons = {}
	self.stateButtons = {}
	self.mirrorButtons = {}
	self.planeButtons = {}
	self.gridButtons = {}
	self.anchorButtons = {}
	self.editModeButtons = {}
	self.sections = {} -- state name -> the gui objects shown only in that state
	self.section = nil -- state the objects being created belong to (nil = always visible)
	self.order = 0

	local gui = Instance.new("ScreenGui")
	gui.Name = "VehicleBuilder"
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	self.gui = gui

	local panel = Instance.new("ScrollingFrame")
	panel.Size = UDim2.new(0, PANEL_WIDTH, PANEL_TALLEST, 0)
	panel.Position = UDim2.new(0, 12, PANEL_TOP, 0)
	panel:SetAttribute("SkinFixed", true) -- its height follows the hints (below)
	panel.BackgroundColor3 = Color3.fromRGB(24, 26, 33)
	panel.BackgroundTransparency = 0.1
	panel.BorderSizePixel = 0
	panel.ScrollBarThickness = 4
	panel.CanvasSize = UDim2.new()
	panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
	panel.Parent = gui
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 10)
	local padding = Instance.new("UIPadding", panel)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, PANEL_PADDING), UDim.new(0, PANEL_PADDING)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, PANEL_PADDING), UDim.new(0, PANEL_PADDING)
	local list = Instance.new("UIListLayout", panel)
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	self.panel = panel

	-- The panel is as tall as what is in it. It scrolls instead when that would run off the screen or
	-- into a left column of control hints.
	local function fitPanel()
		local screen = gui.AbsoluteSize.Y
		if not gui.Enabled or screen <= 0 then
			return
		end
		local tallest = screen * PANEL_TALLEST
		local hints = Hints.leftHeight()
		if hints > 0 then
			tallest = math.min(tallest, screen * (1 - PANEL_TOP) - hints - HINT_MARGIN)
		end
		local height = math.max(tallest, PANEL_SHORTEST)
		local contents = list.AbsoluteContentSize.Y
		if contents > 0 then -- 0 until it has been laid out
			height = math.min(height, contents + PANEL_PADDING * 2)
		end
		panel.Size = UDim2.fromOffset(PANEL_WIDTH, math.ceil(height))
	end
	Hints.beforeLayout(fitPanel) -- as the hints change
	RunService.Heartbeat:Connect(fitPanel) -- and as the screen or the panel's contents do

	-- A pair of buttons: mirroring on / off, and which plane it mirrors across. BuildController owns
	-- the state and calls setMirror, so the keys and the buttons can't disagree.
	local function mirrorButtons(parent: Instance)
		local button = self:_button(parent, "Mirror: ON [M]", SELECTED, function()
			handlers.onMirror(not self.mirror)
		end)
		table.insert(self.mirrorButtons, button)
		local plane = self:_button(parent, "Plane: L/R", NORMAL, handlers.onMirrorPlane)
		table.insert(self.planeButtons, plane)
	end
	self.mirror = true

	-- Grid size and where the grid starts. BuildController owns the state (GridState) and calls
	-- setGrid, so the keys and the buttons can't disagree.
	local function gridButtons(parent: Instance)
		table.insert(self.gridButtons, self:_button(parent, "Grid: 1 [H]", NORMAL, handlers.onGridSize))
		table.insert(self.anchorButtons, self:_button(parent, "Anchor: Part", NORMAL, handlers.onGridAnchor))
	end

	-- always visible
	self:_header("VEHICLE BUILDER   [B]")
	self.status = self:_label("Pick a part and click the floor", Color3.fromRGB(200, 205, 215))
	local tabs = self:_grid(2)
	for _, state in STATES do
		self.stateButtons[state.id] = self:_button(tabs, state.label, NORMAL, function()
			handlers.onState(state.id)
		end)
	end

	-- 1: BUILD
	self:_begin("build")
	self:_header("PARTS")
	local parts = self:_grid(1)
	local allParts = self:_button(parts, "All parts", ACTION, function()
		self:togglePicker()
	end)
	Keybinds.onChanged(function()
		allParts.Text = `All parts  [{Keybinds.actionName("Keys.Parts")}]`
	end)
	self:_materialPicker(parts, handlers.onMaterial)
	self:_colourPicker(parts, handlers.onPaint)
	self:_toolButton(parts, "paint", "Paint placed blocks", handlers.onTool)
	self.colourOnlyButton = self:_button(parts, "Painting: material + colour", NORMAL, handlers.onColourOnly)
	self:_header("RECENT")
	self.recentFrame = self:_grid(2)
	self.recent = {}
	self.recentButtons = {}
	self.onPart = handlers.onPart
	self.picker = PartPicker.new(gui, handlers.onPart)
	self:_header("TOOLS")
	local tools = self:_grid(2)
	self:_toolButton(tools, "remove", "Remove  [X]", handlers.onTool)
	mirrorButtons(tools)
	gridButtons(tools)
	self:_button(tools, "Turn part  [G]", NORMAL, handlers.onTurn)

	-- 2: EDIT
	self:_begin("edit")
	self:_header("EDIT PART")
	self:_label(
		"Click a part, then drag it to move it (grab a side face to move it up or down). Pick what the handles do (resizing is for square blocks):",
		HINT
	)
	local editModes = self:_grid(2)
	for _, item in { { "resize", "Resize (cubes)" }, { "rotate", "Rotate (rings)" } } do
		self.editModeButtons[item[1]] = self:_button(editModes, item[2], NORMAL, function()
			handlers.onEditMode(item[1])
		end)
	end
	local edit = self:_grid(2)
	self.angleButton = self:_button(edit, `Snap: {Config.Build.AngleDefault}°`, NORMAL, handlers.onAngleStep)
	for _, axis in { "X", "Y", "Z" } do
		local hint = if axis == "X" then "across" elseif axis == "Y" then "up" else "along"
		self:_button(edit, `Rotate {axis} ({hint})`, NORMAL, function()
			handlers.onEdit("rotate", axis)
		end)
	end
	self:_button(edit, "Scale x2", NORMAL, function()
		handlers.onEdit("scale", 2)
	end)
	self:_button(edit, "Scale x1/2", NORMAL, function()
		handlers.onEdit("scale", 0.5)
	end)
	mirrorButtons(edit)
	gridButtons(edit)

	-- 3: WHEELS
	self:_begin("wheels")
	self:_header("DRIVETRAIN")
	local drivetrain = self:_grid(3)
	for _, mode in Catalog.DrivetrainModes do
		self.driveButtons[mode] = self:_button(drivetrain, mode, NORMAL, function()
			handlers.onDrivetrain(mode)
		end)
	end
	self:_header("PER-WHEEL OVERRIDE")
	local flags = self:_grid(2)
	self:_toolButton(flags, "flag:Driven", "Toggle Driven", handlers.onTool)
	self:_toolButton(flags, "flag:Steers", "Toggle Steers", handlers.onTool)
	self:_label("Click a wheel to override it. Wheels you override are left alone by the drivetrain buttons.", HINT)

	-- 5: GROUPS
	self:_begin("groups")
	self:_header("JOINT GROUPS")
	self:_label(
		"Pick a group, then click hinges, motors and pistons to put them in it. Each group is moved on its own while driving.",
		HINT
	)
	local groups = self:_grid(4)
	for channel = 1, Config.Channels.Count do
		local key = "channel:" .. channel
		self:_toolButton(groups, key, tostring(channel), handlers.onTool)
		self.toolButtons[key].TextColor3 = Config.Channels.Colors[channel]
	end
	local groupOptions = self:_grid(2)
	mirrorButtons(groupOptions)

	-- 4: MOVE
	self:_begin("move")
	self:_header("MOVE VEHICLE")
	self:_label(
		"Hold the left button on the vehicle and drag it across the ground; the scroll wheel raises / lowers it while you hold it.",
		HINT
	)
	local move = self:_grid(2)
	self:_button(move, "Raise  [R]", NORMAL, function()
		handlers.onTransform("lift", 1)
	end)
	self:_button(move, "Lower  [T]", NORMAL, function()
		handlers.onTransform("lift", -1)
	end)
	self:_button(move, "Rotate L  [Q]", NORMAL, function()
		handlers.onTransform("rotate", 1)
	end)
	self:_button(move, "Rotate R  [E]", NORMAL, function()
		handlers.onTransform("rotate", -1)
	end)

	-- 6: PROPERTIES (the settings themselves are in PropertiesPanel, on the right)
	self:_begin("props")
	self:_header("PROPERTIES")
	self:_label(
		"Click a module to select it, then change its settings in the panel on the right: engine power, joint limits, speeds, wing area and more.",
		HINT
	)
	local propertyOptions = self:_grid(2)
	mirrorButtons(propertyOptions)

	-- always visible
	self:_begin(nil)
	self:_header("VEHICLE")
	local actions = self:_grid(1)
	self:_button(actions, "Get in and drive  [F]", ACTION, handlers.onDrive)
	self:_button(actions, "Destroy vehicle", DANGER, handlers.onDestroy)
	for key, button in self.toolButtons do
		local itemId = key:match("^item:(.+)$")
		if itemId then
			PartInfo.bind(button, itemId)
		end
	end
	return self
end

function BuildUI:togglePicker()
	self.picker:setOpen(not self.picker:isOpen())
end

-- Keeps the last few parts used. A part already there stays put, so buttons don't jump around
function BuildUI:_remember(id: string)
	if table.find(self.recent, id) then
		return
	end
	table.insert(self.recent, 1, id)
	local dropped = self.recent[7]
	if dropped then
		self.recent[7] = nil
		self.recentButtons[dropped]:Destroy()
		self.recentButtons[dropped] = nil
		PartInfo.hideTooltip()
	end
	local button = self:_button(self.recentFrame, Catalog.Items[id].Name, NORMAL, function()
		self.onPart(id)
	end)
	PartInfo.bind(button, id)
	self.recentButtons[id] = button
	for index, other in self.recent do
		self.recentButtons[other].LayoutOrder = index
	end
end

function BuildUI:setAngleStep(degrees: number)
	self.angleButton.Text = `Snap: {degrees}°`
end

local function corner(parent: Instance, radius: number)
	Instance.new("UICorner", parent).CornerRadius = UDim.new(0, radius)
end

local function text(parent: Instance, content: string, x: number, y: number, width: number, height: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Position = UDim2.fromOffset(x, y)
	label.Size = UDim2.fromOffset(width, height)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.TextSize = 11
	label.TextColor3 = HINT
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = content
	label.Parent = parent
	return label
end

-- what a material's card shows as bars, each against the highest of all the materials
local STATS = {
	{ label = "Weight", field = "Density" },
	{ label = "Strength", field = "Toughness" },
	{ label = "Grip", field = "Friction" },
}

local function highest(field: string): number
	local most = 0
	for _, material in Materials.Items do
		most = math.max(most, material[field])
	end
	return most
end

-- A cube really made of the material, in a small 3D view (a flat colour can't show the texture)
local function preview(parent: Instance, material: any)
	local view = Instance.new("ViewportFrame")
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(140, 140, 150)
	view.LightColor = Color3.new(1, 1, 1)
	view.LightDirection = Vector3.new(-0.4, -1, -0.7)

	local cube = Instance.new("Part")
	cube.Size = Vector3.one * 4
	cube.Material = material.Material
	cube.Color = material.Color or Color3.fromRGB(150, 156, 168)
	cube.Transparency = material.Transparency
	cube.Parent = view

	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(Vector3.new(1, 0.8, 1).Unit * 13, Vector3.zero)
	camera.Parent = view
	view.CurrentCamera = camera
	view.Parent = parent
end

-- A preview, the name, and a bar for each of STATS
local function materialCard(card: TextButton, material: any)
	local swatch = Instance.new("Frame")
	swatch.AnchorPoint = Vector2.new(0, 0.5)
	swatch.Position = UDim2.new(0, 6, 0.5, 0)
	swatch.Size = UDim2.fromOffset(54, 54)
	swatch.BackgroundTransparency = 1
	swatch.Parent = card
	preview(swatch, material)

	local name = text(card, material.Name, 64, 6, 140, 18)
	name.Font = Enum.Font.GothamBold
	name.TextSize = 14
	name.TextColor3 = Color3.new(1, 1, 1)

	for index, stat in STATS do
		local y = 26 + (index - 1) * 15
		text(card, stat.label, 64, y, 50, 14)
		local track = Instance.new("Frame")
		track.Position = UDim2.fromOffset(118, y + 4)
		track.Size = UDim2.fromOffset(60, 6)
		track.BackgroundColor3 = NORMAL
		track.BorderSizePixel = 0
		track.Parent = card
		corner(track, 3)
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(math.clamp(material[stat.field] / highest(stat.field), 0.04, 1), 1)
		fill.BackgroundColor3 = SELECTED
		fill.BorderSizePixel = 0
		fill.Parent = track
		corner(fill, 3)
		text(card, tostring(material[stat.field]), 182, y, 30, 14)
	end
end

-- A button in the panel that opens a window of materials. The window is a TextButton so clicks on it
-- never fall through and place a part behind it.
function BuildUI:_materialPicker(parent: Instance, onPick: (string) -> ())
	local window = Instance.new("TextButton")
	window.Text = ""
	window.AutoButtonColor = false
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromOffset(682, 304) -- three cards by three
	window.BackgroundColor3 = Color3.fromRGB(24, 26, 33)
	window.BorderSizePixel = 0
	window.ZIndex = 10
	window.Visible = false
	window.Parent = self.gui
	corner(window, 12)
	self.materialWindow = window

	local title = text(window, "Material", 16, 10, 200, 28)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 18
	title.TextColor3 = Color3.new(1, 1, 1)
	local close = self:_button(window, "X", NORMAL, function()
		window.Visible = false
	end)
	close.Position = UDim2.new(1, -40, 0, 10)
	close.Size = UDim2.fromOffset(28, 28)

	local cards = Instance.new("Frame")
	cards.Position = UDim2.fromOffset(12, 48)
	cards.Size = UDim2.new(1, -24, 1, -60)
	cards.BackgroundTransparency = 1
	cards.Parent = window
	local grid = Instance.new("UIGridLayout", cards)
	grid.CellSize = UDim2.fromOffset(214, 76)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder

	self.materialOutlines = {}
	for order, id in Materials.Order do
		local card = self:_button(cards, "", Color3.fromRGB(34, 37, 47), function()
			window.Visible = false
			onPick(id)
		end)
		card.LayoutOrder = order
		materialCard(card, Materials.Items[id])
		local outline = Instance.new("UIStroke", card)
		outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		outline.Color = SELECTED
		outline.Thickness = 2
		outline.Enabled = id == "standard"
		self.materialOutlines[id] = outline
	end
	for _, object in window:GetDescendants() do
		if object:IsA("GuiObject") then
			object.ZIndex = 11 -- above the window itself
		end
	end

	self.materialButton = self:_button(parent, "Material: Standard", ACTION, function()
		window.Visible = not window.Visible
		self.colourWindow.Visible = false
	end)
end

local SWATCHES = {
	"F2F3F3", "A3A8B0", "5C6068", "1B1D21",
	"D9443A", "F08A24", "F5CD30", "8BC34A",
	"2E8B57", "2BB3C0", "2F80ED", "2B3A8C",
	"8E5BD9", "E85D9E", "8B5A2B",
}

-- A button in the panel that opens a window of colours: the swatches, "Default" (the material's own),
-- and a box for any other colour as hex
function BuildUI:_colourPicker(parent: Instance, onPick: (string?) -> ())
	local window = Instance.new("TextButton") -- so clicks on it never place a part behind it
	window.Text = ""
	window.AutoButtonColor = false
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromOffset(232, 300)
	window.BackgroundColor3 = Color3.fromRGB(24, 26, 33)
	window.BorderSizePixel = 0
	window.ZIndex = 10
	window.Visible = false
	window.Parent = self.gui
	corner(window, 12)
	self.colourWindow = window

	local title = text(window, "Colour", 16, 10, 150, 28)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 18
	title.TextColor3 = Color3.new(1, 1, 1)
	local close = self:_button(window, "X", NORMAL, function()
		window.Visible = false
	end)
	close.Position = UDim2.new(1, -40, 0, 10)
	close.Size = UDim2.fromOffset(28, 28)

	local swatches = Instance.new("Frame")
	swatches.Position = UDim2.fromOffset(16, 48)
	swatches.Size = UDim2.fromOffset(200, 200)
	swatches.BackgroundTransparency = 1
	swatches.Parent = window
	local grid = Instance.new("UIGridLayout", swatches)
	grid.CellSize = UDim2.fromOffset(44, 44)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder

	self.paintOutlines = {}
	local function swatch(order: number, hex: string?)
		local button = self:_button(swatches, if hex then "" else "Default", if hex then Color3.fromHex(hex) else NORMAL, function()
			window.Visible = false
			onPick(hex)
		end)
		button.LayoutOrder = order
		button.TextSize = 10
		local outline = Instance.new("UIStroke", button)
		outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		outline.Color = Color3.new(1, 1, 1)
		outline.Thickness = 2
		outline.Enabled = hex == nil
		self.paintOutlines[hex or ""] = outline
	end
	swatch(0, nil)
	for order, hex in SWATCHES do
		swatch(order, hex)
	end

	local box = Instance.new("TextBox")
	box.Position = UDim2.fromOffset(16, 256)
	box.Size = UDim2.fromOffset(200, 30)
	box.BackgroundColor3 = NORMAL
	box.BorderSizePixel = 0
	box.Font = Enum.Font.Gotham
	box.TextSize = 13
	box.TextColor3 = Color3.new(1, 1, 1)
	box.PlaceholderText = "Other: hex, e.g. #FF8800"
	box.PlaceholderColor3 = HINT
	box.Text = ""
	box.ClearTextOnFocus = false
	box.Parent = window
	corner(box, 6)
	box.FocusLost:Connect(function()
		local hex = Materials.sanitizePaint((box.Text:gsub("[#%s]", "")))
		if hex then
			window.Visible = false
			onPick(hex)
		elseif box.Text ~= "" then
			box.Text = ""
			box.PlaceholderText = "Needs 6 hex digits"
		end
	end)
	for _, object in window:GetDescendants() do
		if object:IsA("GuiObject") then
			object.ZIndex = 11 -- above the window itself
		end
	end

	self.paintButton = self:_button(parent, "Colour: Default", NORMAL, function()
		window.Visible = not window.Visible
		self.materialWindow.Visible = false
	end)
end

-- The button takes on the colour, with text that stays readable on it
function BuildUI:setPaint(hex: string?)
	local colour = if hex then Color3.fromHex(hex) else NORMAL
	local light = colour.R * 0.3 + colour.G * 0.6 + colour.B * 0.1 > 0.6
	self.paintButton.Text = if hex then `Colour: #{hex}` else "Colour: Default"
	self.paintButton.BackgroundColor3 = colour
	self.paintButton.TextColor3 = if light then Color3.new(0, 0, 0) else Color3.new(1, 1, 1)
	for key, outline in self.paintOutlines do
		outline.Enabled = key == (hex or "")
	end
end

function BuildUI:setColourOnly(only: boolean)
	self.colourOnlyButton.Text = if only then "Painting: colour only" else "Painting: material + colour"
end

function BuildUI:setMaterial(id: string)
	self.materialButton.Text = `Material: {Materials.Items[id].Name}`
	for key, outline in self.materialOutlines do
		outline.Enabled = key == id
	end
end

function BuildUI:_begin(state: string?)
	self.section = state
end

function BuildUI:_register(object: GuiObject)
	local state = self.section
	if state then
		self.sections[state] = self.sections[state] or {}
		table.insert(self.sections[state], object)
	end
end

function BuildUI:setState(state: string)
	self.materialWindow.Visible = false
	self.colourWindow.Visible = false
	if state ~= "build" then
		self.picker:setOpen(false)
	end
	for name, objects in self.sections do
		for _, object in objects do
			object.Visible = name == state
		end
	end
	for name, button in self.stateButtons do
		button.BackgroundColor3 = if name == state then SELECTED else NORMAL
	end
	self.panel.CanvasPosition = Vector2.zero
end

function BuildUI:setEditMode(mode: string)
	for name, button in self.editModeButtons do
		button.BackgroundColor3 = if name == mode then SELECTED else NORMAL
	end
end

function BuildUI:_nextOrder(): number
	self.order += 1
	return self.order
end

function BuildUI:_header(text: string)
	local label = Instance.new("TextLabel")
	label.LayoutOrder = self:_nextOrder()
	label.Size = UDim2.new(1, 0, 0, 22)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 12
	label.TextColor3 = Color3.fromRGB(130, 170, 240)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	self:_register(label)
	label.Parent = self.panel
end

function BuildUI:_label(text: string, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.LayoutOrder = self:_nextOrder()
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.TextSize = 13
	label.TextWrapped = true
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Text = text
	self:_register(label)
	label.Parent = self.panel
	return label
end

function BuildUI:_grid(columns: number): Frame
	local frame = Instance.new("Frame")
	frame.LayoutOrder = self:_nextOrder()
	frame.Size = UDim2.new(1, 0, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.BackgroundTransparency = 1
	self:_register(frame)
	frame.Parent = self.panel
	local grid = Instance.new("UIGridLayout", frame)
	grid.CellSize = UDim2.new(1 / columns, -4, 0, 28)
	grid.CellPadding = UDim2.fromOffset(4, 4)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	return frame
end

function BuildUI:_button(parent: Instance, text: string, color: Color3, onClick: () -> ()): TextButton
	local button = Instance.new("TextButton")
	button.BackgroundColor3 = color
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Font = Enum.Font.GothamMedium
	button.TextSize = 13
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Text = text
	button.Parent = parent
	Instance.new("UICorner", button).CornerRadius = UDim.new(0, 6)
	button.Activated:Connect(onClick)
	return button
end

function BuildUI:_toolButton(parent: Instance, key: string, text: string, onTool: (string) -> ())
	self.toolButtons[key] = self:_button(parent, text, NORMAL, function()
		onTool(key)
	end)
end

function BuildUI:setVisible(visible: boolean)
	self.gui.Enabled = visible
	if not visible then
		self.picker:setOpen(false)
	end
end

function BuildUI:setStatus(text: string, isError: boolean?)
	self.status.Text = text
	self.status.TextColor3 = if isError then Color3.fromRGB(240, 120, 110) else Color3.fromRGB(200, 205, 215)
end

function BuildUI:setSelected(toolKey: string?)
	local id = toolKey and toolKey:match("^item:(.+)$")
	if id then
		self:_remember(id)
	end
	self.picker:setSelected(id)
	for other, button in self.recentButtons do
		button.BackgroundColor3 = if other == id then SELECTED else NORMAL
	end
	for key, button in self.toolButtons do
		button.BackgroundColor3 = if key == toolKey then SELECTED else NORMAL
	end
end

function BuildUI:setMirror(enabled: boolean, plane: string)
	self.mirror = enabled
	for _, button in self.mirrorButtons do
		button.Text = if enabled then "Mirror: ON [M]" else "Mirror: OFF [M]"
		button.BackgroundColor3 = if enabled then SELECTED else NORMAL
	end
	for _, button in self.planeButtons do
		button.Text = `Plane: {Mirror.SHORT[plane]}`
	end
end

-- cell: the grid size in studs; anchor: "part" or "core"
function BuildUI:setGrid(cell: number, anchor: string)
	for _, button in self.gridButtons do
		button.Text = `Grid: {cell} [H]`
	end
	for _, button in self.anchorButtons do
		button.Text = if anchor == "part" then "Anchor: Part" else "Anchor: Core"
		button.BackgroundColor3 = if anchor == "part" then SELECTED else NORMAL
	end
end

function BuildUI:setDrivetrain(mode: string?)
	for name, button in self.driveButtons do
		button.BackgroundColor3 = if name == mode then SELECTED else NORMAL
	end
end

return BuildUI