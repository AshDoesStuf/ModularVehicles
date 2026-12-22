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
		if input.KeyCode == Enum.KeyCode.Backspace or Keybinds.set(slot, input.KeyCode) then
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

local function capture(slot: number)
	Keybinds.setCapturing(slot)
	ContextActionService:BindActionAtPriority(
		ACTION_NAME,
		onKey,
		false,
		Enum.ContextActionPriority.High.Value + 100,
		Enum.UserInputType.Keyboard
	)
end

-- Adds the section to the menu, using layout orders from `order` upwards
function KeybindsSection.render(parent: Instance, order: number)
	label(parent, order, "THRUSTER KEYS", HEADER, Enum.Font.GothamBold)
	label(
		parent,
		order + 1,
		"Click a slot, then press a key (Backspace cancels). WASD, arrows and Space are taken by the seat. A key another slot has is swapped over. Saved for next time.",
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
end

return KeybindsSection
