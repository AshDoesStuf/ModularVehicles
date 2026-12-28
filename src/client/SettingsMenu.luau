--[[
	SettingsMenu
	The panel for HOW a vehicle (and the game) behaves, next to the Garage button (Config.Keys.Settings,
	or the button in the top right). Two kinds of switch, both listed in shared/Settings:

	  VEHICLE   belongs to one vehicle: the one you are sitting in, else your active one. Stored on the
	            vehicle as an attribute (the server owns it, see server/VehicleSettings), so it is
	            remembered per vehicle and the driving code just reads it with Settings.get.
	  PERSONAL  belongs to you and lives on this client, until you leave: control hints, the driving
	            readout, sprinting. Each is applied by a small function in APPLY below.

	It is only a view: a click on a vehicle switch is a request to the server, and the menu redraws when
	the attribute really changes.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local Settings = require(Shared.Settings)

local HUD = require(script.Parent.HUD)
local Hints = require(script.Parent.Hints)
local Keybinds = require(script.Parent.Keybinds)
local Modal = require(script.Parent.Modal)
local KeybindsSection = require(script.Parent.KeybindsSection)
local Feedback = require(script.Parent.Feedback)
local Panels = require(script.Parent.Panels)
local Sprint = require(script.Parent.Sprint)
local VehicleEffects = require(script.Parent.VehicleEffects)

local SettingsMenu = {}

local PANEL = Color3.fromRGB(24, 26, 33)
local NORMAL = Color3.fromRGB(48, 52, 64)
local ACTION = Color3.fromRGB(60, 150, 100)
local TEXT = Color3.fromRGB(235, 238, 245)
local HINT = Color3.fromRGB(140, 148, 165)

local player = Players.LocalPlayer

-- Personal switches: what to do when one changes. A key in Settings.Client with no entry here still
-- shows in the menu and keeps its value, for other code to read.
local APPLY: { [string]: (boolean) -> () } = {
	Hints = Hints.setVisible,
	HUD = HUD.setVisible,
	Sprint = Sprint.setEnabled,
	Effects = function(on: boolean)
		VehicleEffects.setEnabled(on)
		Feedback.setEnabled(on)
	end,
}

-- Vehicle switches that don't use the general remote
local CUSTOM: { [string]: (Model, boolean) -> () } = {
	KeepRunning = function(vehicle, on)
		Remotes.SetKeepRunning:FireServer(vehicle, on)
	end,
}

local clientValues: { [string]: boolean } = {}
for _, setting in Settings.Client do
	clientValues[setting.key] = setting.default
end

local panel: ScrollingFrame
local content: Frame
local drawn = "" -- what the panel was last drawn from, so it only redraws when that changes

local function round(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function listLayout(parent: Instance)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = parent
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

local function clear(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- The vehicle the vehicle switches act on: the one you are seated in, else your active one
local function targetVehicle(): Model?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local seated = seat and seat.Parent
	if
		seated
		and seated:IsA("Model")
		and CollectionService:HasTag(seated, Config.Tags.Vehicle)
		and seated:GetAttribute("OwnerId") == player.UserId
	then
		return seated
	end
	for _, model in CollectionService:GetTagged(Config.Tags.Vehicle) do
		if model:IsA("Model") and model:GetAttribute("OwnerId") == player.UserId and model:GetAttribute("Active") == true then
			return model
		end
	end
	return nil
end

local function vehicleName(vehicle: Model): string
	local body = Catalog.bodyDef(vehicle:GetAttribute("BodyId"))
	return `{if body then body.Name else "Vehicle"} #{vehicle:GetAttribute("VehicleId") or "?"}`
end

-- Everything the panel shows, as one string: when it changes, the panel is drawn again
local function snapshot(vehicle: Model?): string
	local parts = { if vehicle then vehicleName(vehicle) else "none" }
	if vehicle then
		for _, setting in Settings.Vehicle do
			table.insert(parts, tostring(Settings.get(vehicle, setting.key)))
		end
	end
	for _, setting in Settings.Client do
		table.insert(parts, tostring(clientValues[setting.key]))
	end
	table.insert(parts, tostring(Keybinds.revision))
	return table.concat(parts, "|")
end

-- A switch: the button says what it is and whether it is on, the line under it says what it does
local function toggleRow(parent: Instance, order: number, setting: Settings.Setting, on: boolean, onClick: () -> ())
	local holder = Instance.new("Frame")
	holder.Size = UDim2.new(1, 0, 0, 0)
	holder.AutomaticSize = Enum.AutomaticSize.Y
	holder.BackgroundTransparency = 1
	holder.LayoutOrder = order
	listLayout(holder)
	holder.Parent = parent

	local button = makeButton(holder, `{setting.label}: {if on then "ON" else "OFF"}`, if on then ACTION else NORMAL, onClick)
	button.LayoutOrder = 1
	makeLabel(holder, setting.info, 2)
end

local function render()
	local vehicle = targetVehicle()
	drawn = snapshot(vehicle)
	clear(content)

	makeHeader(content, if vehicle then `VEHICLE: {vehicleName(vehicle)}` else "VEHICLE", 1)
	if vehicle then
		for index, setting in Settings.Vehicle do
			toggleRow(content, 1 + index, setting, Settings.get(vehicle, setting.key), function()
				local on = not Settings.get(vehicle, setting.key)
				local send = CUSTOM[setting.key]
				if send then
					send(vehicle, on)
				else
					Remotes.SetVehicleSetting:FireServer(vehicle, setting.key, on)
				end
			end)
		end
	else
		makeLabel(content, "No vehicle yet: spawn one in the Garage first.", 2)
	end

	local base = 2 + #Settings.Vehicle
	makeHeader(content, "YOU", base)
	for index, setting in Settings.Client do
		toggleRow(content, base + index, setting, clientValues[setting.key], function()
			local on = not clientValues[setting.key]
			clientValues[setting.key] = on
			local apply = APPLY[setting.key]
			if apply then
				apply(on)
			end
			render()
		end)
	end
	makeLabel(content, "Your own switches last until you leave the game.", base + #Settings.Client + 1)

	KeybindsSection.render(content, base + #Settings.Client + 2)
end

local function setOpen(open: boolean)
	panel.Visible = open
	if open then
		Panels.opened("settings")
		render()
	else
		KeybindsSection.cancel()
	end
end

function SettingsMenu.toggle()
	setOpen(not panel.Visible)
end

function SettingsMenu.init()
	Keybinds.init()

	local gui = Instance.new("ScreenGui")
	gui.Name = "VehicleSettings"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 11 -- the button stays above the menus (see Modal)
	gui.Parent = player:WaitForChild("PlayerGui")

	-- right under the Garage button (110 x 28, 12 from the top and right edges)
	local openButton = makeButton(
		gui,
		"Settings",
		PANEL,
		SettingsMenu.toggle,
		UDim2.new(0, 110, 0, 28),
		true
	)
	openButton.Position = UDim2.new(1, -122, 0, 46)
	Keybinds.onChanged(function()
		openButton.Text = `Settings [{UserInputService:GetStringForKeyCode(Config.Keys.Settings)}]`
	end)

	-- same place and size as the Garage panel (Panels keeps the two from being open at once)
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

	content = Instance.new("Frame")
	content.Size = UDim2.new(1, 0, 0, 0)
	content.AutomaticSize = Enum.AutomaticSize.Y
	content.BackgroundTransparency = 1
	listLayout(content)
	content.Parent = panel

	local body = Modal.wrap(panel, "Settings", function()
		setOpen(false)
	end)

	content.Parent = body

	Panels.register("settings", function()
		setOpen(false)
	end)

	-- put every personal switch at its starting value
	for _, setting in Settings.Client do
		local apply = APPLY[setting.key]
		if apply then
			apply(clientValues[setting.key])
		end
	end

	-- while it is open, redraw whenever what it shows changes (a switch flipped, another vehicle chosen)
	RunService.Heartbeat:Connect(function()
		if panel.Visible and snapshot(targetVehicle()) ~= drawn then
			render()
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Config.Keys.Settings then
			SettingsMenu.toggle()
		end
	end)
end

return SettingsMenu
