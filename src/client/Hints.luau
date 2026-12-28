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
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Space = require(script.Parent.Space)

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

local PRIORITY = { "drive", "crew", "build" } -- first one with a list wins

local LEFT_MARGIN = 12 -- how far the columns sit from the edges, when no panel is in the way
local RIGHT_MARGIN = 12
local GAP = 12 -- the least space between the middle bar and whatever is beside it
-- where hints that don't name a side go: "middle" (the bar) or "left" (the column)
local DEFAULT_SIDE = "left"
local MIDDLE_SPACING = 14 -- between hints in the middle bar, and between its lines when it wraps
local MIDDLE_PADDING = 14 -- inside the middle bar, left and right
local MIN_MIDDLE = 260 -- the middle bar never gets narrower than this, however small the screen

type Hint = { key: any, text: string, side: string? }

local gui: ScreenGui
local bar: Frame -- the bar in the middle
local leftBar: Frame -- the column at the bottom left
local rightBar: Frame -- the column at the bottom right
local signature = ""
local order = 0
local lists: { [string]: { Hint } } = {}
local hidden = false -- switched off in the Settings menu
local middleWidth = 0 -- how wide the middle bar would be on one line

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

-- How wide a whole hint comes out: keycaps, 4 between, then the label with 4 before it
local function hintWidth(hint: Hint): number
	local size = TextService:GetTextSize(hint.text, 14, Enum.Font.GothamMedium, Vector2.new(1000, 24))
	return keysWidth(hint) + 4 + 4 + math.ceil(size.X)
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

-- `keyWidth` (side columns) gives every row's keycaps the same width, so the labels line up too.
-- Returns the keycaps' frame and its layout, for matchKeyWidths.
local function makeHint(hint: Hint, parent: Frame, keyWidth: number?): (Frame, UIListLayout)
	local holder = Instance.new("Frame")
	holder.LayoutOrder = nextOrder()
	holder.AutomaticSize = Enum.AutomaticSize.XY
	holder.Size = UDim2.new()
	holder.BackgroundTransparency = 1
	holder:SetAttribute("SkinRow", true)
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
	return keyHolder, keyLayout
end

-- keysWidth only estimates, and keycaps can be drawn wider than that (larger text settings, for one),
-- which put the label on top of them. So a column goes by what is really on screen: every row's keycap
-- frame is as wide as the widest row's keycaps.
local function matchKeyWidths(rows: { { holder: Frame, layout: UIListLayout } }, estimate: number)
	local function fit()
		local width = 0
		for _, row in rows do
			width = math.max(width, row.layout.AbsoluteContentSize.X)
		end
		if width <= 0 then
			width = estimate -- nothing has been laid out yet
		end
		for _, row in rows do
			row.holder.Size = UDim2.fromOffset(math.ceil(width), 24)
		end
	end
	for _, row in rows do
		row.layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
	end
	fit()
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
	frame:SetAttribute("SkinFixed", true)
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
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.Padding = UDim.new(0, MIDDLE_SPACING)
		layout.Wraps = true
		-- relayout sets the width; only the height follows the content
		frame.AutomaticSize = Enum.AutomaticSize.Y
	end
	return frame
end

-- Puts the columns at the bottom corners, moved inwards only as far as the panels really there need,
-- then fits the middle bar in what is left, wrapping onto more lines when there isn't room for one.
-- It stays centred on the screen for as long as it fits there.
local function relayout()
	local screen = gui.AbsoluteSize.X
	if screen <= 0 then
		return
	end
	local panels = Space.panels(gui)
	local bottom = gui.AbsolutePosition.Y + gui.AbsoluteSize.Y - 16
	local edge = gui.AbsolutePosition.X

	local left = GAP
	local barHeight = math.max(bar.AbsoluteSize.Y, 40)
	if leftBar.Visible then
		local size = leftBar.AbsoluteSize
		local x = Space.past(panels, edge + LEFT_MARGIN, bottom - size.Y, bottom, size.X, GAP) - edge
		leftBar.Position = UDim2.new(0, x, 1, -16)
		left = x + size.X + GAP
	end
	left = Space.past(panels, edge + left, bottom - barHeight, bottom, 1, GAP) - edge

	local right = GAP
	if rightBar.Visible then
		local size = rightBar.AbsoluteSize
		local x = Space.before(panels, edge + screen - RIGHT_MARGIN, bottom - size.Y, bottom, size.X, GAP) - edge
		rightBar.Position = UDim2.new(1, x - screen, 1, -16)
		right = screen - x + size.X + GAP
	end
	right = screen - (Space.before(panels, edge + screen - right, bottom - barHeight, bottom, 1, GAP) - edge)

	local room = screen - left - right
	local width = math.min(middleWidth, math.max(room, MIN_MIDDLE))
	local centre = math.max(left + width / 2, math.min(screen / 2, screen - right - width / 2))
	bar.Size = UDim2.fromOffset(width, 0)
	bar.Position = UDim2.new(0, centre, 1, -16)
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
	leftBar.Position = UDim2.new(0, LEFT_MARGIN, 1, -16)

	rightBar = makeBar(true)
	rightBar.AnchorPoint = Vector2.new(1, 1)
	rightBar.Position = UDim2.new(1, -RIGHT_MARGIN, 1, -16)

	-- the side columns only know their size a moment after they are filled, and the window can change
	for _, object in { gui, leftBar, rightBar } :: { GuiBase2d } do
		object:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	end
	-- and other panels open, close and move
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited > 0.2 and gui.Enabled then
			waited = 0
			relayout()
		end
	end)
end

local function render(list: { Hint }, owner: string)
	-- which bar each hint goes in
	local middle, left, right = {}, {}, {}
	for _, hint in list do
		local side = hint.side or DEFAULT_SIDE
		table.insert(if side == "left" then left elseif side == "right" then right else middle, hint)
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
			if child:IsA("Frame") and not child:GetAttribute("SkinAdded") then
				child:Destroy()
			end
		end
	end
	order = 0
	middleWidth = MIDDLE_PADDING * 2
	for index, hint in middle do
		makeHint(hint, bar)
		middleWidth += hintWidth(hint) + (if index > 1 then MIDDLE_SPACING else 0)
	end
	middleWidth += 2 -- rounding must not push the last hint onto a second line
	for _, column in { { left, leftBar }, { right, rightBar } } do
		local hints, frame = column[1], column[2]
		local keyWidth = 0
		for _, hint in hints do
			keyWidth = math.max(keyWidth, keysWidth(hint))
		end
		local rows = {}
		for _, hint in hints do
			local holder, layout = makeHint(hint, frame, keyWidth)
			table.insert(rows, { holder = holder, layout = layout })
		end
		matchKeyWidths(rows, keyWidth)
	end
	bar.Visible = #middle > 0
	leftBar.Visible = #left > 0
	rightBar.Visible = #right > 0
	relayout()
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

-- How tall the middle bar is right now (0 when it isn't shown), for things that sit above it
function Hints.middleHeight(): number
	return if gui and gui.Enabled and bar.Visible then bar.AbsoluteSize.Y else 0
end

function Hints.clear(owner: string)
	if lists[owner] then
		lists[owner] = nil
		refresh()
	end
end

return Hints
