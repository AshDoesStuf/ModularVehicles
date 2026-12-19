--[[
	Hints
	Console-style control prompts along the bottom of the screen: a keycap plus what it does.

	  Hints.init()
	  Hints.set("build", { { key = "LMB", text = "Place" }, { key = Enum.KeyCode.G, text = "Turn part" } })
	  Hints.clear("build")

	`key` can be a string ("LMB"), a KeyCode, or a list of those (shown as separate keycaps).
	Each caller ("build", "drive") keeps its own list and the bar shows the highest priority one.
	set() is cheap to call every frame: nothing is rebuilt unless the hints actually changed.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Hints = {}

local CAP_COLOR = Color3.fromRGB(235, 238, 245)
local CAP_TEXT = Color3.fromRGB(28, 30, 38)
local LABEL_COLOR = Color3.fromRGB(215, 220, 232)

local SHORT = {
	LeftShift = "Shift",
	RightShift = "Shift",
	LeftControl = "Ctrl",
	RightControl = "Ctrl",
	Space = "Space",
}

local PRIORITY = { "drive", "build" } -- first one with a list wins

local gui: ScreenGui
local bar: Frame
local signature = ""
local order = 0
local lists: { [string]: { { key: any, text: string } } } = {}

local function keyName(key: any): string
	if typeof(key) == "EnumItem" then
		local short = SHORT[key.Name]
		if short then
			return short
		end
		local name = UserInputService:GetStringForKeyCode(key :: Enum.KeyCode)
		return if name ~= "" then name else key.Name
	end
	return tostring(key)
end

local function nextOrder(): number
	order += 1
	return order
end

local function makeCap(parent: Instance, text: string)
	local cap = Instance.new("TextLabel")
	cap.LayoutOrder = nextOrder()
	cap.AutomaticSize = Enum.AutomaticSize.X
	cap.Size = UDim2.fromOffset(0, 24)
	cap.BackgroundColor3 = CAP_COLOR
	cap.BorderSizePixel = 0
	cap.Font = Enum.Font.GothamBold
	cap.TextSize = 13
	cap.TextColor3 = CAP_TEXT
	cap.Text = text
	cap.Parent = parent
	Instance.new("UICorner", cap).CornerRadius = UDim.new(0, 6)
	local minSize = Instance.new("UISizeConstraint", cap)
	minSize.MinSize = Vector2.new(24, 24)
	local padding = Instance.new("UIPadding", cap)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 7), UDim.new(0, 7)
end

local function makeHint(hint: { key: any, text: string })
	local holder = Instance.new("Frame")
	holder.LayoutOrder = nextOrder()
	holder.AutomaticSize = Enum.AutomaticSize.XY
	holder.Size = UDim2.new()
	holder.BackgroundTransparency = 1
	holder.Parent = bar

	local layout = Instance.new("UIListLayout", holder)
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)

	local keys = if typeof(hint.key) == "table" then hint.key else { hint.key }
	for _, key in keys do
		makeCap(holder, keyName(key))
	end

	local label = Instance.new("TextLabel")
	label.LayoutOrder = nextOrder()
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 24)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 14
	label.TextColor3 = LABEL_COLOR
	label.Text = hint.text
	label.Parent = holder
	local padding = Instance.new("UIPadding", label)
	padding.PaddingLeft = UDim.new(0, 4)
end

function Hints.init()
	gui = Instance.new("ScreenGui")
	gui.Name = "ControlHints"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -16)
	bar.AutomaticSize = Enum.AutomaticSize.XY
	bar.Size = UDim2.new()
	bar.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	bar.BackgroundTransparency = 0.25
	bar.BorderSizePixel = 0
	bar.Parent = gui
	Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 10)

	local padding = Instance.new("UIPadding", bar)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 14), UDim.new(0, 14)

	local layout = Instance.new("UIListLayout", bar)
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 20)
end

local function render(list: { { key: any, text: string } })
	-- only rebuild when something visible changed
	local parts = {}
	for _, hint in list do
		local keys = if typeof(hint.key) == "table" then hint.key else { hint.key }
		for _, key in keys do
			table.insert(parts, keyName(key))
		end
		table.insert(parts, hint.text)
	end
	local newSignature = table.concat(parts, "|")
	if newSignature == signature then
		return
	end
	signature = newSignature

	for _, child in bar:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	order = 0
	for _, hint in list do
		makeHint(hint)
	end
end

local function refresh()
	local shown
	for _, owner in PRIORITY do
		if lists[owner] then
			shown = lists[owner]
			break
		end
	end
	gui.Enabled = shown ~= nil
	if shown then
		render(shown)
	end
end

-- Each caller keeps its own list ("build" or "drive"); the bar shows the highest priority one.
function Hints.set(owner: string, list: { { key: any, text: string } })
	lists[owner] = list
	refresh()
end

function Hints.clear(owner: string)
	if lists[owner] then
		lists[owner] = nil
		refresh()
	end
end

return Hints
