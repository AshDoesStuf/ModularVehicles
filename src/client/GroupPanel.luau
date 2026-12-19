--[[
	GroupPanel
	A small panel on the right while driving: one row per joint group the vehicle has, a button to
	switch group mode on / off, and the selected group highlighted. Clicking a row selects that group
	(and turns group mode on). Pure view: DriveController owns the state (see Groups).

	  GroupPanel.init({ onToggle = fn(), onSelect = fn(channel) })
	  GroupPanel.update(entries, on, selected)   -- every frame; entries = { { channel, label, keys? } }
	  GroupPanel.hide()
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local GroupPanel = {}

local NORMAL = Color3.fromRGB(48, 52, 64)
local SELECTED = Color3.fromRGB(70, 130, 220)
local ACTION = Color3.fromRGB(60, 150, 100)
local HINT = Color3.fromRGB(140, 148, 165)

local handlers
local gui: ScreenGui?
local frame: Frame
local toggleButton: TextButton
local helpLabel: TextLabel
local rows: { [number]: TextButton } = {}
local signature = ""

function GroupPanel.init(newHandlers)
	handlers = newHandlers
end

local function button(parent: Instance, order: number, height: number): TextButton
	local item = Instance.new("TextButton")
	item.LayoutOrder = order
	item.Size = UDim2.new(1, 0, 0, height)
	item.BorderSizePixel = 0
	item.AutoButtonColor = true
	item.Font = Enum.Font.GothamMedium
	item.TextSize = 13
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.Parent = parent
	Instance.new("UICorner", item).CornerRadius = UDim.new(0, 6)
	local padding = Instance.new("UIPadding", item)
	padding.PaddingLeft = UDim.new(0, 8)
	return item
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "VehicleGroups"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(1, 0.5)
	frame.Position = UDim2.new(1, -12, 0.5, 0)
	frame.Size = UDim2.fromOffset(230, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.BackgroundColor3 = Color3.fromRGB(24, 26, 33)
	frame.BackgroundTransparency = 0.1
	frame.BorderSizePixel = 0
	frame.Parent = gui
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
	local padding = Instance.new("UIPadding", frame)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	local list = Instance.new("UIListLayout", frame)
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder

	local header = Instance.new("TextLabel")
	header.LayoutOrder = 0
	header.Size = UDim2.new(1, 0, 0, 20)
	header.BackgroundTransparency = 1
	header.Font = Enum.Font.GothamBold
	header.TextSize = 12
	header.TextColor3 = Color3.fromRGB(130, 170, 240)
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.Text = "JOINT GROUPS"
	header.Parent = frame

	toggleButton = button(frame, 1, 28)
	toggleButton.TextColor3 = Color3.new(1, 1, 1)
	toggleButton.TextXAlignment = Enum.TextXAlignment.Center
	toggleButton.Activated:Connect(function()
		if handlers then
			handlers.onToggle()
		end
	end)

	helpLabel = Instance.new("TextLabel")
	helpLabel.LayoutOrder = 1000
	helpLabel.Size = UDim2.new(1, 0, 0, 0)
	helpLabel.AutomaticSize = Enum.AutomaticSize.Y
	helpLabel.BackgroundTransparency = 1
	helpLabel.Font = Enum.Font.Gotham
	helpLabel.TextSize = 12
	helpLabel.TextWrapped = true
	helpLabel.TextColor3 = HINT
	helpLabel.TextXAlignment = Enum.TextXAlignment.Left
	helpLabel.TextYAlignment = Enum.TextYAlignment.Top
	helpLabel.Parent = frame
end

local function keyName(key: Enum.KeyCode): string
	local name = game:GetService("UserInputService"):GetStringForKeyCode(key)
	return if name ~= "" then name else key.Name
end

-- Text for the "keys" column of a row: the group's own key pair, if it has one
function GroupPanel.keysText(pair: { Enum.KeyCode }?): string?
	if not pair then
		return nil
	end
	return `{keyName(pair[1])} / {keyName(pair[2])}`
end

function GroupPanel.update(entries: { { channel: number, label: string, keys: string? } }, on: boolean, selected: number)
	if not gui then
		build()
	end
	local screen = gui :: ScreenGui
	screen.Enabled = #entries > 0
	if #entries == 0 then
		return
	end

	-- rebuild the rows only when the set of groups changes
	local parts = {}
	for _, entry in entries do
		table.insert(parts, `{entry.channel}:{entry.label}:{entry.keys or ""}`)
	end
	local newSignature = table.concat(parts, "|")
	if newSignature ~= signature then
		signature = newSignature
		for _, row in rows do
			row:Destroy()
		end
		rows = {}
		for index, entry in entries do
			local row = button(frame, 10 + index, 26)
			row.TextColor3 = Config.Channels.Colors[entry.channel] or Color3.new(1, 1, 1)
			row.Text = if entry.keys then `{entry.channel}   {entry.label}   [{entry.keys}]` else `{entry.channel}   {entry.label}`
			row.Activated:Connect(function()
				if handlers then
					handlers.onSelect(entry.channel)
				end
			end)
			rows[entry.channel] = row
		end
	end

	for channel, row in rows do
		row.BackgroundColor3 = if on and channel == selected then SELECTED else NORMAL
	end
	toggleButton.Text = if on then "Group mode: ON  [M]" else "Group mode: OFF  [M]"
	toggleButton.BackgroundColor3 = if on then ACTION else NORMAL
	helpLabel.Text = if on
		then `Only group {selected} moves. [ ] picks the group, R / T move it.`
		else "Every group moves on its own keys. Turn group mode on to pick one group at a time."
end

function GroupPanel.hide()
	if gui then
		gui.Enabled = false
	end
	signature = ""
end

return GroupPanel
