--[[
	KeybindsSection
	The "THRUSTER KEYS" part of the Settings menu: one button per slot. Click it, then press the new
	key (Backspace cancels). While it waits, the keyboard is swallowed so the press does nothing else.
]]

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local Keybinds = require(script.Parent.Keybinds)

local KeybindsSection = {}

local ACTION_NAME = "VehicleRebindKey"

local NORMAL = Color3.fromRGB(48, 52, 64)
local SECTION = Color3.fromRGB(92, 74, 140) -- fold-out headers, so they stand apart from the keys under them
local WAITING = Color3.fromRGB(70, 130, 220)
local HEADER = Color3.fromRGB(200, 205, 215)
local HINT = Color3.fromRGB(140, 148, 165)
local WARNING = Color3.fromRGB(235, 185, 90)

local function label(parent: Instance, order: number, text: string, color: Color3, font: Enum.Font?)
	local item = Instance.new("TextLabel")
	item.Size = UDim2.new(1, 0, 0, 18)
	item.AutomaticSize = Enum.AutomaticSize.Y
	item.BackgroundTransparency = 1
	item.Font = font or Enum.Font.Gotham
	item.TextSize = 12
	item.TextColor3 = color
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.TextWrapped = true
	item.Text = text
	item.LayoutOrder = order
	item.Parent = parent
end

local function button(parent: Instance, order: number, text: string, color: Color3, onClick: () -> ()): TextButton
	local item = Instance.new("TextButton")
	item.Size = UDim2.new(1, 0, 0, 28)
	item.BackgroundColor3 = color
	item.BorderSizePixel = 0
	item.Font = Enum.Font.GothamMedium
	item.TextSize = 13
	item.TextColor3 = Color3.new(1, 1, 1)
	item.Text = text
	item.LayoutOrder = order
	item.Activated:Connect(onClick)
	Instance.new("UICorner", item).CornerRadius = UDim.new(0, 6)
	item.Parent = parent
	return item
end

function KeybindsSection.cancel()
	ContextActionService:UnbindAction(ACTION_NAME)
	Keybinds.setCapturing(nil)
end

local function onKey(_, state: Enum.UserInputState, input: InputObject)
	local slot = Keybinds.capturing
	if slot and state == Enum.UserInputState.Begin then
		-- a reserved key is ignored: keep waiting for another
		local set = if type(slot) == "string" then Keybinds.setAction else Keybinds.set
		if input.KeyCode == Enum.KeyCode.Backspace or set(slot, input.KeyCode) then
			Keybinds.setCapturing(nil)
			-- unbind after this press has been dealt with, so nothing else reacts to it
			task.defer(function()
				if not Keybinds.capturing then
					ContextActionService:UnbindAction(ACTION_NAME)
				end
			end)
		end
	end
	return Enum.ContextActionResult.Sink
end

local function capture(slot: any)
	Keybinds.setCapturing(slot)
	ContextActionService:BindActionAtPriority(
		ACTION_NAME,
		onKey,
		false,
		Enum.ContextActionPriority.High.Value + 100,
		Enum.UserInputType.Keyboard
	)
end

local SECTIONS = { { "general", "GENERAL KEYS" }, { "driving", "DRIVING KEYS" }, { "build", "BUILD MODE KEYS" } }
local open: { [string]: boolean } = {}

local function renderActions(parent: Instance, order: number)
	for _, section in SECTIONS do
		local id, title = section[1], section[2]
		button(parent, order, `{title} {if open[id] then "-" else "+"}`, SECTION, function()
			open[id] = not open[id]
			KeybindsSection.cancel()
			Keybinds.revision += 1
		end)
		order += 1
		if not open[id] then
			continue
		end
		for _, entry in Keybinds.Actions do
			if entry.section ~= id then
				continue
			end
			local waiting = Keybinds.capturing == entry.id
			local item = button(
				parent,
				order,
				`{entry.label}: {if waiting then "press a key..." else Keybinds.actionName(entry.id)}`,
				if waiting then WAITING else NORMAL,
				function()
					if Keybinds.capturing == entry.id then
						KeybindsSection.cancel()
					else
						capture(entry.id)
					end
				end
			)
			item.Size = UDim2.new(0.92, 0, 0, 26) -- narrower than the header: reads as belonging to it
			order += 1
			local conflict = Keybinds.actionConflict(entry.id)
			if conflict then
				label(parent, order, `Same key as: {conflict}`, WARNING)
				order += 1
			end
		end
	end
	button(parent, order, "Reset these to defaults", NORMAL, function()
		KeybindsSection.cancel()
		Keybinds.resetActions()
	end)
end

-- Adds the section to the menu, using layout orders from `order` upwards
function KeybindsSection.render(parent: Instance, order: number)
	label(parent, order, "THRUSTER KEYS", HEADER, Enum.Font.GothamBold)
	label(
		parent,
		order + 1,
		"Click a slot, then press a key (Backspace cancels). WASD, arrows, Space, I, O, / and Esc are taken. A key another slot has is swapped over. Saved for next time.",
		HINT
	)

	local nextOrder = order + 2
	for slot = 1, Keybinds.Count do
		local waiting = Keybinds.capturing == slot
		local item = button(
			parent,
			nextOrder,
			if waiting then `Slot {slot}: press a key...` else `Slot {slot}: {Keybinds.name(slot)}`,
			if waiting then WAITING else NORMAL,
			function()
				if Keybinds.capturing == slot then
					KeybindsSection.cancel()
				else
					capture(slot)
				end
			end
		)
		item.TextColor3 = if waiting then Color3.new(1, 1, 1) else Config.Channels.Colors[slot] or Color3.new(1, 1, 1)
		nextOrder += 1

		local conflict = Keybinds.conflictOf(slot)
		if conflict then
			label(parent, nextOrder, `Also used for: {conflict}`, WARNING)
			nextOrder += 1
		end
	end

	button(parent, nextOrder, "Reset to numpad keys", NORMAL, function()
		KeybindsSection.cancel()
		Keybinds.reset()
	end)
	renderActions(parent, nextOrder + 1)
end

return KeybindsSection
