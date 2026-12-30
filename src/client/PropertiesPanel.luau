--[[
	PropertiesPanel
	The panel on the right of the Properties tab: what is selected and one row per setting (see
	shared/Properties). A number row is a text box with - / + beside it; an on / off row is one button; a
	key row is a button that takes the next key pressed; a blueprint row is a button that steps through the
	saved blueprints a Loader can take. The rows scroll when there are many. Pure
	view: Inspector owns the selection and sends the changes, and the values shown are read straight from
	the part's attributes every frame, so they follow whatever the server has.

	  PropertiesPanel.init({
	    onSet = fn(parts, name, value), onNudge = fn(parts, spec, direction),
	    onToggle = fn(parts, spec), onReset = fn(parts),
	  })
	  PropertiesPanel.update(parts)  -- every frame while the tab is open; parts = the selection, maybe empty
	  PropertiesPanel.hide()
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Properties = require(Shared.Properties)

local Keybinds = require(script.Parent.Keybinds)
local KeybindsSection = require(script.Parent.KeybindsSection)
local LoaderPreview = require(script.Parent.LoaderPreview)
local ProgramEditor = require(script.Parent.ProgramEditor)

local PropertiesPanel = {}

local NORMAL = Color3.fromRGB(48, 52, 64)
local SELECTED = Color3.fromRGB(70, 130, 220)
local FIELD = Color3.fromRGB(32, 35, 44)
local HINT = Color3.fromRGB(140, 148, 165)
local TEXT = Color3.fromRGB(200, 205, 215)

local ROW_HEIGHT = 28
local BUTTON_WIDTH = 26 -- the - and + buttons
local KEY_ACTION = "VehicleSeatKey"
local ROWS_TOP = 260 -- room kept for what is above and below the rows when working out their height
local EDIT_HOLD = 0.5 -- seconds a typed value stays on screen while the server's answer comes back

type Row = {
	spec: Properties.Spec,
	parts: { BasePart }, -- the selected parts that have this setting
	holder: Frame,
	box: TextBox?, -- number rows
	toggle: TextButton?, -- on / off rows
	key: TextButton?, -- key rows
	pick: TextButton?, -- blueprint rows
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
local scroller: ScrollingFrame
local scrollerLayout: UIListLayout
local waiting: Row? = nil -- the key row that takes the next key press
local shownParts: { BasePart } = {} -- whose rows are on screen
local shownSignature: string? = nil -- the selection and its rows (nil: nothing built yet)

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

	scroller = Instance.new("ScrollingFrame")
	scroller.LayoutOrder = 10
	scroller.Size = UDim2.new(1, 0, 0, 0)
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.ScrollBarThickness = 4
	scroller.ScrollingDirection = Enum.ScrollingDirection.Y
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.CanvasSize = UDim2.new()
	scroller.Parent = frame
	scrollerLayout = Instance.new("UIListLayout", scroller)
	scrollerLayout.Padding = UDim.new(0, 4)
	scrollerLayout.SortOrder = Enum.SortOrder.LayoutOrder

	programButton = button(frame, "Edit program")
	programButton.LayoutOrder = 800
	programButton.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	programButton.Activated:Connect(function()
		if #shownParts == 1 then
			ProgramEditor.open(shownParts[1])
		end
	end)

	resetButton = button(frame, "Reset to defaults")
	resetButton.LayoutOrder = 900
	resetButton.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	resetButton.Activated:Connect(function()
		if handlers and #shownParts > 0 then
			handlers.onReset(shownParts)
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

local function stopWaiting()
	if not waiting then
		return
	end
	local mine = Keybinds.capturing == waiting
	waiting = nil
	ContextActionService:UnbindAction(KEY_ACTION)
	if mine then -- else the Settings menu is waiting for a key of its own: leave that alone
		Keybinds.setCapturing(nil)
	end
end

-- The next key pressed becomes the row's key (Backspace: back to the sitter's own). The keyboard is
-- swallowed meanwhile, as in KeybindsSection.
local function waitForKey(row: Row)
	KeybindsSection.cancel()
	stopWaiting()
	waiting = row
	Keybinds.setCapturing(row)
	ContextActionService:BindActionAtPriority(KEY_ACTION, function(_, state, input)
		if waiting == row and state == Enum.UserInputState.Begin then
			local name = input.KeyCode.Name
			local clear = input.KeyCode == Enum.KeyCode.Backspace
			-- a reserved key is ignored: keep waiting for another
			if clear or Properties.sanitize(row.spec, name) then
				handlers.onSet(row.parts, row.spec.name, if clear then "" else name)
				-- unbind after this press has been dealt with, so nothing else reacts to it
				task.defer(stopWaiting)
			end
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 100, Enum.UserInputType.Keyboard)
end

local function keyText(value: any): string
	if typeof(value) ~= "string" or value == "" then
		return "Default"
	end
	local found, text = pcall(function()
		return UserInputService:GetStringForKeyCode((Enum.KeyCode :: any)[value])
	end)
	return if found and text:match("%S") then text:upper() else value
end

-- The blueprint after `current` among those with a dock: none, then each in turn
local function nextBlueprint(current: any): string
	local names = { "" }
	for _, blueprint in LoaderPreview.blueprints do
		if blueprint.dock then
			table.insert(names, blueprint.name)
		end
	end
	return names[(table.find(names, current) or 1) % #names + 1]
end

local function addRow(parts: { BasePart }, spec: Properties.Spec, order: number)
	local holder = Instance.new("Frame")
	holder.LayoutOrder = order
	holder.Size = UDim2.new(1, -6, 0, ROW_HEIGHT) -- clear of the scroll bar
	holder.BackgroundTransparency = 1
	holder.Parent = scroller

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

	local row: Row = { spec = spec, parts = parts, holder = holder, holdUntil = 0 }

	if spec.type == "boolean" then
		local toggle = button(holder, "")
		toggle.AnchorPoint = Vector2.new(1, 0)
		toggle.Position = UDim2.fromScale(1, 0)
		toggle.Size = UDim2.new(0.5, -4, 1, 0)
		toggle.Activated:Connect(function()
			handlers.onToggle(parts, spec)
		end)
		row.toggle = toggle
	elseif spec.type == "key" then
		local key = button(holder, "")
		key.AnchorPoint = Vector2.new(1, 0)
		key.Position = UDim2.fromScale(1, 0)
		key.Size = UDim2.new(0.5, -4, 1, 0)
		key.Activated:Connect(function()
			if waiting == row then
				stopWaiting()
			else
				waitForKey(row)
			end
		end)
		row.key = key
	elseif spec.type == "blueprint" then
		local pick = button(holder, "")
		pick.AnchorPoint = Vector2.new(1, 0)
		pick.Position = UDim2.fromScale(1, 0)
		pick.Size = UDim2.new(0.5, -4, 1, 0)
		pick.TextTruncate = Enum.TextTruncate.AtEnd
		pick.Activated:Connect(function()
			handlers.onSet(parts, spec.name, nextBlueprint(Properties.valueOf(parts[1], spec)))
		end)
		row.pick = pick
	else
		local minus = button(holder, "-")
		minus.Position = UDim2.new(0.5, 0, 0, 0)
		minus.Size = UDim2.new(0, BUTTON_WIDTH, 1, 0)
		minus.Activated:Connect(function()
			handlers.onNudge(parts, spec, -1)
		end)

		local plus = button(holder, "+")
		plus.AnchorPoint = Vector2.new(1, 0)
		plus.Position = UDim2.fromScale(1, 0)
		plus.Size = UDim2.new(0, BUTTON_WIDTH, 1, 0)
		plus.Activated:Connect(function()
			handlers.onNudge(parts, spec, 1)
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
				handlers.onSet(parts, spec.name, typed)
			end
		end)
		row.box = box
	end
	table.insert(rows, row)
end

type Entry = { spec: Properties.Spec, parts: { BasePart } }

-- Every setting any selected part has. Settings that share a name but not a unit (a hinge's speed and
-- a piston's) get separate rows.
local function collect(parts: { BasePart }): { Entry }
	local entries: { Entry } = {}
	local byKey: { [string]: Entry } = {}
	local cache = {}
	for _, part in parts do
		for _, spec in Properties.forPart(part) do
			if spec.shown and not spec.shown(part, cache) then
				continue
			end
			local key = `{spec.name}|{spec.label}|{spec.unit or ""}`
			local entry = byKey[key]
			if not entry then
				entry = { spec = spec, parts = {} }
				byKey[key] = entry
				table.insert(entries, entry)
			end
			table.insert(entry.parts, part)
		end
	end
	return entries
end

local function nameOf(part: BasePart): string
	local def = Catalog.Items[part:GetAttribute("ItemId")]
	return if def then def.Name else part.Name
end

-- Starts the panel over for another selection
local function rebuild(parts: { BasePart }, entries: { Entry })
	stopWaiting()
	for _, row in rows do
		row.holder:Destroy()
	end
	rows = {}
	shownParts = table.clone(parts)

	if #parts == 0 then
		nameLabel.Text = "Nothing selected"
		helpLabel.Text = "Click a part, or drag a box over several. Shift adds to the selection."
	else
		nameLabel.Text = if #parts == 1 then nameOf(parts[1]) else `{#parts} parts selected`
		helpLabel.Text = if #entries == 0
			then "Nothing to adjust here."
			elseif #parts == 1 then "Type a value or use - / +. Mirror (M) copies a change to this part's twin."
			else "A change only applies to the selected parts that have that setting (count shown)."
		for index, entry in entries do
			local spec = entry.spec
			if #parts > 1 then
				spec = table.clone(spec)
				spec.label = `{spec.label} [{#entry.parts}]`
			end
			addRow(entry.parts, spec, 10 + index)
		end
	end
	resetButton.Visible = #entries > 0
	programButton.Visible = #parts == 1 and parts[1]:GetAttribute("Kind") == "computer"
end

-- Shows the current values (a box being typed into is left alone)
local function refresh()
	for _, row in rows do
		local value, mixed = nil, false
		for index, part in row.parts do
			local own = Properties.valueOf(part, row.spec)
			if index == 1 then
				value = own
			elseif own ~= value then
				mixed = true
			end
		end
		if row.pick then
			row.pick.Text = if mixed
				then "MIXED"
				elseif value ~= "" then value
				elseif nextBlueprint("") == "" then "None loadable"
				else "None"
		elseif row.key then
			local listening = waiting == row
			row.key.Text = if listening then "press a key..." elseif mixed then "MIXED" else keyText(value)
			row.key.BackgroundColor3 = if listening then SELECTED else NORMAL
		elseif row.toggle then
			local on = not mixed and value == true
			row.toggle.Text = if mixed then "MIXED" elseif on then "ON" else "OFF"
			row.toggle.BackgroundColor3 = if on then SELECTED else NORMAL
		elseif row.box and not row.box:IsFocused() and os.clock() >= row.holdUntil then
			local text = if mixed then "mixed" else format(row.spec, value)
			if row.box.Text ~= text then
				row.box.Text = text
			end
			-- a joint's group number is drawn in that group's colour, like its tag over the part
			local tint = if not mixed and row.spec.channel and typeof(value) == "number"
				then Config.Channels.Colors[value]
				else nil
			row.box.TextColor3 = tint or Color3.new(1, 1, 1)
		end
	end
end

function PropertiesPanel.update(parts: { BasePart })
	if not gui then
		build()
	end
	local screen = gui :: ScreenGui
	screen.Enabled = true

	local entries = collect(parts)
	local marks = {}
	for _, part in parts do
		table.insert(marks, tostring(part:GetAttribute("Uid")))
	end
	for _, entry in entries do
		table.insert(marks, `{entry.spec.name}:{#entry.parts}`)
	end
	local signature = table.concat(marks, ",")
	if signature ~= shownSignature or parts[1] ~= shownParts[1] then
		shownSignature = signature
		rebuild(parts, entries)
	end
	-- something else (the Settings menu) has started waiting for a key
	if waiting and Keybinds.capturing ~= waiting then
		stopWaiting()
	end
	refresh()
	local tallest = math.max(150, screen.AbsoluteSize.Y - ROWS_TOP)
	scroller.Size = UDim2.new(1, 0, 0, math.min(scrollerLayout.AbsoluteContentSize.Y, tallest))
	ProgramEditor.check()
end

function PropertiesPanel.hide()
	stopWaiting()
	ProgramEditor.hide()
	if gui then
		gui.Enabled = false
	end
	-- forget what was on screen, so the panel starts clean the next time
	shownParts = {}
	shownSignature = nil
end

return PropertiesPanel
