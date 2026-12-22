--[[
	PropertiesPanel
	The panel on the right of the Properties tab: the selected module's name and one row per setting (see
	shared/Properties). A number row is a text box with - / + beside it; an on / off row is one button. Pure
	view: Inspector owns the selection and sends the changes, and the values shown are read straight from
	the part's attributes every frame, so they follow whatever the server has.

	  PropertiesPanel.init({
	    onSet = fn(part, name, value), onNudge = fn(part, spec, direction),
	    onToggle = fn(part, spec), onReset = fn(part),
	  })
	  PropertiesPanel.update(part)   -- every frame while the tab is open; part = the selected part, or nil
	  PropertiesPanel.hide()
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Properties = require(Shared.Properties)

local ProgramEditor = require(script.Parent.ProgramEditor)

local PropertiesPanel = {}

local NORMAL = Color3.fromRGB(48, 52, 64)
local SELECTED = Color3.fromRGB(70, 130, 220)
local FIELD = Color3.fromRGB(32, 35, 44)
local HINT = Color3.fromRGB(140, 148, 165)
local TEXT = Color3.fromRGB(200, 205, 215)

local ROW_HEIGHT = 28
local BUTTON_WIDTH = 26 -- the - and + buttons
local EDIT_HOLD = 0.5 -- seconds a typed value stays on screen while the server's answer comes back

type Row = {
	spec: Properties.Spec,
	holder: Frame,
	box: TextBox?, -- number rows
	toggle: TextButton?, -- on / off rows
	holdUntil: number, -- os.clock() until which the box is left alone
}

local handlers
local gui: ScreenGui?
local frame: Frame
local nameLabel: TextLabel
local helpLabel: TextLabel
local resetButton: TextButton
local programButton: TextButton -- only shown for a Computer
local rows: { Row } = {}
local shownPart: BasePart? = nil -- whose rows are on screen
local shownCount = -1 -- how many rows that is (-1: nothing built yet)

function PropertiesPanel.init(newHandlers)
	handlers = newHandlers
end

local function button(parent: Instance, text: string): TextButton
	local item = Instance.new("TextButton")
	item.BackgroundColor3 = NORMAL
	item.BorderSizePixel = 0
	item.AutoButtonColor = true
	item.Font = Enum.Font.GothamMedium
	item.TextSize = 13
	item.TextColor3 = Color3.new(1, 1, 1)
	item.Text = text
	item.Parent = parent
	Instance.new("UICorner", item).CornerRadius = UDim.new(0, 6)
	return item
end

local function textLabel(order: number, size: number, font: Enum.Font, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextSize = size
	label.TextWrapped = true
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Parent = frame
	return label
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "VehicleProperties"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(1, 0)
	frame.Position = UDim2.new(1, -12, 0, 82) -- below the Garage and Settings buttons
	frame.Size = UDim2.fromOffset(300, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.BackgroundColor3 = Color3.fromRGB(24, 26, 33)
	frame.BackgroundTransparency = 0.1
	frame.BorderSizePixel = 0
	frame.Active = true -- a click on the panel's background must not fall through and pick a part behind it
	frame.Parent = gui
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
	local padding = Instance.new("UIPadding", frame)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	local list = Instance.new("UIListLayout", frame)
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder

	local header = textLabel(0, 12, Enum.Font.GothamBold, Color3.fromRGB(130, 170, 240))
	header.Text = "PROPERTIES"
	nameLabel = textLabel(1, 15, Enum.Font.GothamBold, Color3.new(1, 1, 1))
	helpLabel = textLabel(2, 12, Enum.Font.Gotham, HINT)

	programButton = button(frame, "Edit program")
	programButton.LayoutOrder = 800
	programButton.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	programButton.Activated:Connect(function()
		if shownPart then
			ProgramEditor.open(shownPart)
		end
	end)

	resetButton = button(frame, "Reset to defaults")
	resetButton.LayoutOrder = 900
	resetButton.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	resetButton.Activated:Connect(function()
		if handlers and shownPart then
			handlers.onReset(shownPart)
		end
	end)
end

local function format(spec: Properties.Spec, value: any): string
	if typeof(value) ~= "number" then
		return "?"
	end
	if spec.type == "integer" then
		local whole = math.round(value)
		local name = if spec.names then spec.names[whole] else nil
		return if name then `{whole}: {name}` else tostring(whole)
	end
	return tostring(math.round(value * 1000) / 1000)
end

local function addRow(part: BasePart, spec: Properties.Spec, order: number)
	local holder = Instance.new("Frame")
	holder.LayoutOrder = order
	holder.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	holder.BackgroundTransparency = 1
	holder.Parent = frame

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(0.5, -4, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.TextSize = 13
	label.TextColor3 = TEXT
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = if spec.unit then `{spec.label} ({spec.unit})` else spec.label
	label.Parent = holder

	local row: Row = { spec = spec, holder = holder, holdUntil = 0 }

	if spec.type == "boolean" then
		local toggle = button(holder, "")
		toggle.AnchorPoint = Vector2.new(1, 0)
		toggle.Position = UDim2.fromScale(1, 0)
		toggle.Size = UDim2.new(0.5, -4, 1, 0)
		toggle.Activated:Connect(function()
			handlers.onToggle(part, spec)
		end)
		row.toggle = toggle
	else
		local minus = button(holder, "-")
		minus.Position = UDim2.new(0.5, 0, 0, 0)
		minus.Size = UDim2.new(0, BUTTON_WIDTH, 1, 0)
		minus.Activated:Connect(function()
			handlers.onNudge(part, spec, -1)
		end)

		local plus = button(holder, "+")
		plus.AnchorPoint = Vector2.new(1, 0)
		plus.Position = UDim2.fromScale(1, 0)
		plus.Size = UDim2.new(0, BUTTON_WIDTH, 1, 0)
		plus.Activated:Connect(function()
			handlers.onNudge(part, spec, 1)
		end)

		local box = Instance.new("TextBox")
		box.Position = UDim2.new(0.5, BUTTON_WIDTH + 4, 0, 0)
		box.Size = UDim2.new(0.5, -(BUTTON_WIDTH * 2 + 8), 1, 0)
		box.BackgroundColor3 = FIELD
		box.BorderSizePixel = 0
		box.ClearTextOnFocus = false
		box.Font = Enum.Font.GothamMedium
		box.TextSize = 13
		box.TextColor3 = Color3.new(1, 1, 1)
		box.Parent = holder
		Instance.new("UICorner", box).CornerRadius = UDim.new(0, 6)
		-- a typed value is sent when the box loses focus (Enter, or a click elsewhere). Text that isn't a
		-- number is simply put back to the real value on the next frame.
		box.FocusLost:Connect(function()
			local typed = tonumber(box.Text)
			if typed ~= nil then
				row.holdUntil = os.clock() + EDIT_HOLD
				handlers.onSet(part, spec.name, typed)
			end
		end)
		row.box = box
	end
	table.insert(rows, row)
end

-- Starts the panel over for another part (or for none)
local function rebuild(part: BasePart?, specs: { Properties.Spec })
	for _, row in rows do
		row.holder:Destroy()
	end
	rows = {}
	shownPart = part
	shownCount = #specs

	if not part then
		nameLabel.Text = "Nothing selected"
		helpLabel.Text = "Click a block or module on your vehicle to see its settings and change them."
	else
		local def = Catalog.Items[part:GetAttribute("ItemId")]
		nameLabel.Text = if def then def.Name else part.Name
		helpLabel.Text = if #specs == 0
			then "This part has nothing to adjust."
			else "Type a value or use - / +. Mirror (M) copies a change to this part's twin."
		for index, spec in specs do
			addRow(part, spec, 10 + index)
		end
	end
	resetButton.Visible = #specs > 0
	programButton.Visible = part ~= nil and part:GetAttribute("Kind") == "computer"
end

-- Shows the part's current values (a box being typed into is left alone)
local function refresh(part: BasePart)
	for _, row in rows do
		local value = Properties.valueOf(part, row.spec)
		if row.toggle then
			local on = value == true
			row.toggle.Text = if on then "ON" else "OFF"
			row.toggle.BackgroundColor3 = if on then SELECTED else NORMAL
		elseif row.box and not row.box:IsFocused() and os.clock() >= row.holdUntil then
			local text = format(row.spec, value)
			if row.box.Text ~= text then
				row.box.Text = text
			end
			-- a joint's group number is drawn in that group's colour, like its tag over the part
			local tint = if row.spec.channel and typeof(value) == "number" then Config.Channels.Colors[value] else nil
			row.box.TextColor3 = tint or Color3.new(1, 1, 1)
		end
	end
end

function PropertiesPanel.update(part: BasePart?)
	if not gui then
		build()
	end
	local screen = gui :: ScreenGui
	screen.Enabled = true

	local specs = if part then Properties.forPart(part) else {}
	if part ~= shownPart or #specs ~= shownCount then
		rebuild(part, specs)
	end
	if part then
		refresh(part)
	end
	ProgramEditor.check()
end

function PropertiesPanel.hide()
	ProgramEditor.hide()
	if gui then
		gui.Enabled = false
	end
	-- forget what was on screen, so the panel starts clean the next time
	shownPart = nil
	shownCount = -1
end

return PropertiesPanel
