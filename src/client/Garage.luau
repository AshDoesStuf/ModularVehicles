--[[
	Garage
	The panel for everything about WHICH vehicle you are working with (Config.Keys.Garage, or the
	button in the top right):
	  - your vehicles: pick the active one, drive one by remote control, delete one
	  - a new vehicle: pick a core, with or without a driver seat
	  - blueprints: save the active vehicle (in build mode), spawn a saved one, delete one

	It is only a view: the server owns the vehicles and blueprints, and sends the whole picture
	(`VehicleList`) after every change. Every click is a request to the server.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Keybinds = require(script.Parent.Keybinds)
local Modal = require(script.Parent.Modal)
local Remotes = require(Shared.Remotes)

local Panels = require(script.Parent.Panels)

local Garage = {}

local PANEL = Color3.fromRGB(24, 26, 33)
local NORMAL = Color3.fromRGB(48, 52, 64)
local SELECTED = Color3.fromRGB(70, 130, 220)
local ACTION = Color3.fromRGB(60, 150, 100)
local DANGER = Color3.fromRGB(170, 60, 60)
local TEXT = Color3.fromRGB(235, 238, 245)
local HINT = Color3.fromRGB(140, 148, 165)

local BODY_ORDER = { "core", "chassis", "deck" }

local state = {
	vehicles = {} :: { any },
	blueprints = {} :: { any },
	max = Config.Vehicles.MaxPerPlayer,
	maxBlueprints = Config.Vehicles.MaxBlueprints,
	persistent = true,
}

local selectedBody = "core"
local wantSeat = Config.Vehicles.DefaultSeat

local panel: Frame
local vehicleHeader: TextLabel
local vehicleList: Frame
local blueprintHeader: TextLabel
local blueprintList: Frame
local notice: TextLabel
local nameBox: TextBox
local seatButton: TextButton
local spawnButton: TextButton
local bodyButtons: { [string]: TextButton } = {}

local function round(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function listLayout(parent: Instance, horizontal: boolean?)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	if horizontal then
		layout.FillDirection = Enum.FillDirection.Horizontal
	end
	layout.Parent = parent
	return layout
end

local function makeLabel(parent: Instance, text: string, order: number, color: Color3?, size: number?): TextLabel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 18)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.TextSize = size or 12
	label.TextColor3 = color or HINT
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.Text = text
	label.LayoutOrder = order
	label.Parent = parent
	return label
end

local function makeHeader(parent: Instance, text: string, order: number): TextLabel
	local label = makeLabel(parent, text, order, Color3.fromRGB(200, 205, 215), 13)
	label.Font = Enum.Font.GothamBold
	return label
end

local function makeButton(parent: Instance, text: string, color: Color3, onClick: () -> (), size: UDim2?, bold: boolean?): TextButton
	local button = Instance.new("TextButton")
	button.Size = size or UDim2.new(1, 0, 0, 28)
	button.BackgroundColor3 = color
	button.BorderSizePixel = 0
	button.FontFace = Font.new(
			"rbxasset://fonts/families/GothamSSm.json",
			if bold then Enum.FontWeight.Bold else Enum.FontWeight.Medium
	)
	button.TextSize = 13
	button.TextColor3 = TEXT
	button.TextTruncate = Enum.TextTruncate.AtEnd
	button.Text = text
	button.Activated:Connect(onClick)
	round(button, 6)
	button.Parent = parent
	return button
end

-- A button that has to be pressed twice (it asks "Sure?" in between), for things that can't be undone
local function makeConfirmButton(parent: Instance, text: string, size: UDim2, onConfirm: () -> ()): TextButton
	local armed = false
	local button: TextButton
	button = makeButton(parent, text, DANGER, function()
		if armed then
			armed = false
			onConfirm()
			return
		end
		armed = true
		button.Text = "Sure?"
		task.delay(2, function()
			if armed and button.Parent then
				armed = false
				button.Text = text
			end
		end)
	end, size)
	return button
end

local function clear(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function row(parent: Instance, order: number): Frame
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, 0, 0, 30)
	frame.BackgroundTransparency = 1
	frame.LayoutOrder = order
	listLayout(frame, true)
	frame.Parent = parent
	return frame
end

local function renderVehicles()
	clear(vehicleList)
	vehicleHeader.Text = `YOUR VEHICLES ({#state.vehicles}/{state.max})`
	if #state.vehicles == 0 then
		makeLabel(vehicleList, "None yet: spawn one below", 1)
	end

	for index, vehicle in state.vehicles do
		local line = row(vehicleList, index)
		local text = `{if vehicle.active then "> " else ""}{vehicle.name}  ({vehicle.parts})`
		if not vehicle.seat then
			text ..= "  no seat"
		end
		makeButton(line, text, if vehicle.active then SELECTED else NORMAL, function()
			Remotes.SelectVehicle:FireServer(vehicle.id)
		end, UDim2.new(1, if vehicle.canRemote or vehicle.remote then -92 else -44, 1, 0))
		-- the RC button only shows for a vehicle that carries an RC Receiver module
		if vehicle.canRemote or vehicle.remote then
			makeButton(line, if vehicle.remote then "Stop" else "RC", if vehicle.remote then ACTION else NORMAL, function()
				if vehicle.remote then
					Remotes.StopRemote:FireServer()
				else
					Remotes.StartRemote:FireServer(vehicle.id)
				end
			end, UDim2.new(0, 40, 1, 0))
		end
		makeConfirmButton(line, "x", UDim2.new(0, 40, 1, 0), function()
			Remotes.DestroyVehicle:FireServer(vehicle.id)
		end)
	end

	local full = #state.vehicles >= state.max
	spawnButton.BackgroundColor3 = if full then NORMAL else ACTION
	spawnButton.Text = if full then "Vehicle limit reached" else "Spawn vehicle"
end

local function renderBlueprints()
	clear(blueprintList)
	blueprintHeader.Text = `BLUEPRINTS ({#state.blueprints}/{state.maxBlueprints})`
	if #state.blueprints == 0 then
		makeLabel(blueprintList, "None saved yet", 1)
	end

	for index, blueprint in state.blueprints do
		local line = row(blueprintList, index)
		local text = `{blueprint.name}  ({blueprint.parts})`
		if not blueprint.seat then
			text ..= "  no seat"
		end
		makeButton(line, text, NORMAL, function()
			Remotes.SpawnBlueprint:FireServer(blueprint.name)
		end, UDim2.new(1, -44, 1, 0))
		makeConfirmButton(line, "x", UDim2.new(0, 40, 1, 0), function()
			Remotes.DeleteBlueprint:FireServer(blueprint.name)
		end)
	end

	notice.Text = if state.persistent then "" else "Saved blueprints only last until you leave: the DataStore can't be reached."
end

local function renderSelectors()
	for id, button in bodyButtons do
		button.BackgroundColor3 = if id == selectedBody then SELECTED else NORMAL
	end
	seatButton.Text = if wantSeat then "Driver seat: ON" else "Driver seat: OFF (remote only)"
	seatButton.BackgroundColor3 = if wantSeat then NORMAL else SELECTED
end

local function render()
	renderVehicles()
	renderBlueprints()
end

local function setOpen(open: boolean)
	panel.Visible = open
	if open then
		Panels.opened("garage") -- closes the Settings panel, which sits in the same place
		Remotes.RequestVehicleList:FireServer()
	end
end

function Garage.toggle()
	setOpen(not panel.Visible)
end

function Garage.init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "VehicleGarage"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 11 -- the button stays above the menus (see Modal)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local openButton = makeButton(gui, "Garage", PANEL, Garage.toggle, UDim2.new(0, 110, 0, 28), true)
	openButton.Position = UDim2.new(1, -122, 0, 12)
	Keybinds.onChanged(function()
		openButton.Text = `Garage [{UserInputService:GetStringForKeyCode(Config.Keys.Garage)}]`
	end)

	panel = Instance.new("ScrollingFrame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -12, 0, 116) -- below the Garage, Settings and Radio buttons
	panel.Size = UDim2.new(0, 300, 0.7, 0)
	panel.BackgroundColor3 = PANEL
	panel.BackgroundTransparency = 0.1
	panel.BorderSizePixel = 0
	panel.ScrollBarThickness = 4
	panel.CanvasSize = UDim2.new()
	panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
	panel.Visible = false
	panel.Parent = gui
	round(panel, 10)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	padding.Parent = panel
	local body = Modal.wrap(panel, "Garage", function()
		setOpen(false)
	end)
	Panels.register("garage", function()
		panel.Visible = false
	end)

	listLayout(body)

	local workshopButton = makeButton(body, "Teleport to workshop", ACTION, function()
		Remotes.ToWorkshop:FireServer()
		setOpen(false)
	end)
	workshopButton.LayoutOrder = 0

	-- your vehicles
	vehicleHeader = makeHeader(body, "YOUR VEHICLES", 1)
	vehicleList = Instance.new("Frame")
	vehicleList.Size = UDim2.new(1, 0, 0, 0)
	vehicleList.AutomaticSize = Enum.AutomaticSize.Y
	vehicleList.BackgroundTransparency = 1
	vehicleList.LayoutOrder = 2
	listLayout(vehicleList)
	vehicleList.Parent = body
	makeLabel(
		body,
		`Click one to work on it. RC (vehicles with an RC Receiver module) drives it by remote control [{UserInputService:GetStringForKeyCode(Config.Keys.Remote)}], x deletes it.`,
		3
	)

	-- a new vehicle
	makeHeader(body, "NEW VEHICLE", 4)
	local bodies = Instance.new("Frame")
	bodies.Size = UDim2.new(1, 0, 0, 28)
	bodies.BackgroundTransparency = 1
	bodies.LayoutOrder = 5
	listLayout(bodies, true)
	bodies.Parent = body
	local ids = table.clone(BODY_ORDER)
	local known = {}
	for _, id in ids do
		known[id] = true
	end
	local extra = {}
	for id in Catalog.Bodies do
		if not known[id] then
			table.insert(extra, id)
		end
	end
	table.sort(extra)
	table.move(extra, 1, #extra, #ids + 1, ids)
	local width = 1 / math.max(#ids, 1)
	for _, id in ids do
		if Catalog.Bodies[id] then
			bodyButtons[id] = makeButton(bodies, Catalog.Bodies[id].Name, NORMAL, function()
				selectedBody = id
				renderSelectors()
			end, UDim2.new(width, -4, 1, 0))
		end
	end
	seatButton = makeButton(body, "", NORMAL, function()
		wantSeat = not wantSeat
		renderSelectors()
	end)
	seatButton.LayoutOrder = 6
	spawnButton = makeButton(body, "Spawn vehicle", ACTION, function()
		-- replace = false: this adds a vehicle instead of swapping the active one for it
		Remotes.SpawnBody:FireServer(selectedBody, wantSeat, false)
	end)
	spawnButton.LayoutOrder = 7

	-- blueprints
	blueprintHeader = makeHeader(body, "BLUEPRINTS", 8)
	makeLabel(body, "Build mode [B] only. Saves the active vehicle; click a blueprint to spawn it.", 9)
	nameBox = Instance.new("TextBox")
	nameBox.Size = UDim2.new(1, 0, 0, 28)
	nameBox.BackgroundColor3 = NORMAL
	nameBox.BorderSizePixel = 0
	nameBox.Font = Enum.Font.Gotham
	nameBox.TextSize = 13
	nameBox.TextColor3 = TEXT
	nameBox.PlaceholderText = "Blueprint name"
	nameBox.PlaceholderColor3 = HINT
	nameBox.Text = ""
	nameBox.ClearTextOnFocus = false
	nameBox.LayoutOrder = 10
	round(nameBox, 6)
	nameBox.Parent = body
	local saveButton = makeButton(body, "Save active vehicle", ACTION, function()
		Remotes.SaveBlueprint:FireServer(nameBox.Text)
	end)
	saveButton.LayoutOrder = 11
	blueprintList = Instance.new("Frame")
	blueprintList.Size = UDim2.new(1, 0, 0, 0)
	blueprintList.AutomaticSize = Enum.AutomaticSize.Y
	blueprintList.BackgroundTransparency = 1
	blueprintList.LayoutOrder = 12
	listLayout(blueprintList)
	blueprintList.Parent = body
	notice = makeLabel(body, "", 13, Color3.fromRGB(230, 170, 90))

	renderSelectors()
	render()

	Remotes.VehicleList.OnClientEvent:Connect(function(newState)
		if type(newState) ~= "table" or type(newState.vehicles) ~= "table" or type(newState.blueprints) ~= "table" then
			return
		end
		state = newState
		render()
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Config.Keys.Garage then
			Garage.toggle()
		end
	end)

	Remotes.RequestVehicleList:FireServer()
end

return Garage
