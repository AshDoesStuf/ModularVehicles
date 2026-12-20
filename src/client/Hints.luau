--[[
	Hints
	Console-style control prompts along the bottom of the screen: a keycap plus what it does.

	  Hints.init()
	  Hints.set("build", { { key = "LMB", text = "Place" }, { key = Enum.KeyCode.G, text = "Turn part" } })
	  Hints.clear("build")

	`key` can be a string ("LMB"), a KeyCode, or a list of those (shown as separate keycaps).
	A hint can also say `side = "left"` or `side = "right"` to go in a column at the bottom left /
	bottom right instead of the bar in the middle (anything else, or nothing, means the middle). That
	keeps the middle bar for the controls you are using right now, and the side columns for the rest.
	Each caller ("build", "drive") keeps its own list and the bar shows the highest priority one.
	set() is cheap to call every frame: nothing is rebuilt unless the hints actually changed.
]]

local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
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

-- how far from the left edge of the screen the left column starts, per owner. Build mode has its
-- palette panel down the left side (240 wide at 12), so the column sits to the right of it.
local LEFT_X = { build = 264 }
local DEFAULT_LEFT_X = 12
local RIGHT_MARGIN = 12 -- how far the right column sits from the right edge (the driving group panel is up the right side, centred)

type Hint = { key: any, text: string, side: string? }

local gui: ScreenGui
local bar: Frame -- the bar in the middle
local leftBar: Frame -- the column at the bottom left
local rightBar: Frame -- the column at the bottom right
local signature = ""
local order = 0
local lists: { [string]: { Hint } } = {}
local hidden = false -- switched off in the Settings menu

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

-- How wide makeCap's keycap comes out (text plus 7 padding either side, 24 at least)
local function capWidth(text: string): number
	local size = TextService:GetTextSize(text, 13, Enum.Font.GothamBold, Vector2.new(1000, 24))
	return math.max(size.X + 14, 24)
end

-- How wide a hint's keycaps are all together (4 between them, as in makeHint)
local function keysWidth(hint: Hint): number
	local keys = if typeof(hint.key) == "table" then hint.key else { hint.key }
	local width = 0
	for index, key in keys do
		width += capWidth(keyName(key)) + (if index > 1 then 4 else 0)
	end
	return width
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

-- `keyWidth` (side columns) gives every row's keycaps the same width, so the labels line up too
local function makeHint(hint: Hint, parent: Frame, keyWidth: number?)
	local holder = Instance.new("Frame")
	holder.LayoutOrder = nextOrder()
	holder.AutomaticSize = Enum.AutomaticSize.XY
	holder.Size = UDim2.new()
	holder.BackgroundTransparency = 1
	holder.Parent = parent

	local layout = Instance.new("UIListLayout", holder)
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)

	local keyHolder = Instance.new("Frame")
	keyHolder.LayoutOrder = nextOrder()
	keyHolder.BackgroundTransparency = 1
	if keyWidth then
		keyHolder.Size = UDim2.fromOffset(keyWidth, 24)
	else
		keyHolder.AutomaticSize = Enum.AutomaticSize.X
		keyHolder.Size = UDim2.fromOffset(0, 24)
	end
	keyHolder.Parent = holder
	local keyLayout = Instance.new("UIListLayout", keyHolder)
	keyLayout.FillDirection = Enum.FillDirection.Horizontal
	keyLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	keyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	keyLayout.Padding = UDim.new(0, 4)

	local keys = if typeof(hint.key) == "table" then hint.key else { hint.key }
	for _, key in keys do
		makeCap(keyHolder, keyName(key))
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

-- A dark rounded panel that lays its hints out in a row (the middle bar) or a column (the side ones)
local function makeBar(vertical: boolean): Frame
	local frame = Instance.new("Frame")
	frame.AutomaticSize = Enum.AutomaticSize.XY
	frame.Size = UDim2.new()
	frame.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	frame.BackgroundTransparency = 0.25
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = gui
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)

	local padding = Instance.new("UIPadding", frame)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 14), UDim.new(0, 14)

	local layout = Instance.new("UIListLayout", frame)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	if vertical then
		layout.FillDirection = Enum.FillDirection.Vertical
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
		layout.Padding = UDim.new(0, 8)
	else
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.Padding = UDim.new(0, 20)
	end
	return frame
end

function Hints.init()
	gui = Instance.new("ScreenGui")
	gui.Name = "ControlHints"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	bar = makeBar(false)
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -16)

	leftBar = makeBar(true)
	leftBar.AnchorPoint = Vector2.new(0, 1)
	leftBar.Position = UDim2.new(0, DEFAULT_LEFT_X, 1, -16)

	rightBar = makeBar(true)
	rightBar.AnchorPoint = Vector2.new(1, 1)
	rightBar.Position = UDim2.new(1, -RIGHT_MARGIN, 1, -16)
end

local function render(list: { Hint }, owner: string)
	-- which bar each hint goes in
	local middle, left, right = {}, {}, {}
	for _, hint in list do
		table.insert(if hint.side == "left" then left elseif hint.side == "right" then right else middle, hint)
	end

	-- only rebuild when something visible changed
	local parts = { owner }
	for _, group in { middle, left, right } do
		table.insert(parts, "#")
		for _, hint in group do
			local keys = if typeof(hint.key) == "table" then hint.key else { hint.key }
			for _, key in keys do
				table.insert(parts, keyName(key))
			end
			table.insert(parts, hint.text)
		end
	end
	local newSignature = table.concat(parts, "|")
	if newSignature == signature then
		return
	end
	signature = newSignature

	for _, frame in { bar, leftBar, rightBar } do
		for _, child in frame:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
	end
	order = 0
	for _, hint in middle do
		makeHint(hint, bar)
	end
	for _, column in { { left, leftBar }, { right, rightBar } } do
		local hints, frame = column[1], column[2]
		local keyWidth = 0
		for _, hint in hints do
			keyWidth = math.max(keyWidth, keysWidth(hint))
		end
		for _, hint in hints do
			makeHint(hint, frame, keyWidth)
		end
	end
	bar.Visible = #middle > 0
	leftBar.Visible = #left > 0
	rightBar.Visible = #right > 0
	leftBar.Position = UDim2.new(0, LEFT_X[owner] or DEFAULT_LEFT_X, 1, -16)
end

local function refresh()
	local shown, owner
	for _, name in PRIORITY do
		if lists[name] then
			shown, owner = lists[name], name
			break
		end
	end
	gui.Enabled = shown ~= nil and not hidden
	if shown and owner then
		render(shown, owner)
	end
end

-- Each caller keeps its own list ("build" or "drive"); the bar shows the highest priority one.
function Hints.set(owner: string, list: { Hint })
	lists[owner] = list
	refresh()
end

-- The Settings menu's switch: false hides every hint bar (the lists carry on being kept up to date)
function Hints.setVisible(visible: boolean)
	hidden = not visible
	if gui then
		refresh()
	end
end

function Hints.clear(owner: string)
	if lists[owner] then
		lists[owner] = nil
		refresh()
	end
end

return Hints
