--[[
	Hints
	Console-style control prompts along the bottom of the screen: a keycap plus what it does, each in
	its own small box.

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

-- the size of everything in a hint
local CAP_SIZE = 18 -- keycap height, and its least width
local CAP_TEXT_SIZE = 11
local CAP_PADDING = 5 -- inside a keycap, left and right
local LABEL_SIZE = 12
local SPACING = 3 -- between keycaps
local LABEL_GAP = 6 -- between the keycaps and the label
local ROW_PADDING_LEFT = 4 -- inside a hint's box, left and right
local ROW_PADDING_RIGHT = 4;
local ROW_PADDING_Y = 4 -- and top and bottom
local ROW_HEIGHT = CAP_SIZE + ROW_PADDING_Y * 2
local ROW_SPACING = 4 -- between hints, in a column or in the middle

local LEFT_MARGIN = 12 -- how far the columns sit from the edges, when no panel is in the way
local RIGHT_MARGIN = 12
local GAP = 12 -- the least space between the middle bar and whatever is beside it
-- where hints that don't name a side go: "middle" (the bar) or "left" (the column)
local DEFAULT_SIDE = "left"
local MIN_MIDDLE = 220 -- the middle bar never gets narrower than this, however small the screen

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
local leftRows = 0 -- how many hints are in the left column
local makeRoom: { () -> () } = {} -- panels that resize for the hints (see Hints.beforeLayout)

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

-- How wide makeCap's keycap comes out (text plus the padding either side, CAP_SIZE at least)
local function capWidth(text: string): number
	local size = TextService:GetTextSize(text, CAP_TEXT_SIZE, Enum.Font.GothamBold, Vector2.new(1000, CAP_SIZE))
	return math.max(size.X + CAP_PADDING * 2, CAP_SIZE)
end

-- How wide a hint's keycaps are all together (SPACING between them, as in makeHint)
local function keysWidth(hint: Hint): number
	local keys = if typeof(hint.key) == "table" then hint.key else { hint.key }
	local width = 0
	for index, key in keys do
		width += capWidth(keyName(key)) + (if index > 1 then SPACING else 0)
	end
	return width
end

-- How wide a hint's whole box comes out
local function hintWidth(hint: Hint): number
	local size = TextService:GetTextSize(hint.text, LABEL_SIZE, Enum.Font.GothamMedium, Vector2.new(1000, CAP_SIZE))
	return keysWidth(hint) + LABEL_GAP + math.ceil(size.X) + 12 * 2
end

local function makeCap(parent: Instance, text: string)
	local cap = Instance.new("TextLabel")
	cap.LayoutOrder = nextOrder()
	cap.AutomaticSize = Enum.AutomaticSize.X
	cap.Size = UDim2.fromOffset(0, CAP_SIZE)
	cap.BackgroundColor3 = CAP_COLOR
	cap.BorderSizePixel = 0
	cap.Font = Enum.Font.GothamBold
	cap.TextSize = CAP_TEXT_SIZE
	cap.TextColor3 = CAP_TEXT
	cap.Text = text
	cap.Parent = parent
	Instance.new("UICorner", cap).CornerRadius = UDim.new(0, 4)
	local minSize = Instance.new("UISizeConstraint", cap)
	minSize.MinSize = Vector2.new(CAP_SIZE, CAP_SIZE)
	local padding = Instance.new("UIPadding", cap)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, CAP_PADDING), UDim.new(0, CAP_PADDING)
end

-- `keysLast` puts the label first, so that in the right column the keycaps line up along the edge
local function makeHint(hint: Hint, parent: Frame, keysLast: boolean?)
	local holder = Instance.new("Frame")
	holder.LayoutOrder = nextOrder()
	holder.AutomaticSize = Enum.AutomaticSize.XY
	holder.Size = UDim2.new()
	holder.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	holder.BackgroundTransparency = 0.25
	holder.BorderSizePixel = 0
	holder:SetAttribute("SkinRow", true)
	holder.Parent = parent
	Instance.new("UICorner", holder).CornerRadius = UDim.new(0, 6)

	local edges = Instance.new("UIPadding", holder)
	edges.PaddingTop, edges.PaddingBottom = UDim.new(0, ROW_PADDING_Y), UDim.new(0, ROW_PADDING_Y)
	edges.PaddingLeft, edges.PaddingRight = UDim.new(0, ROW_PADDING_LEFT), UDim.new(0, ROW_PADDING_RIGHT)

	local layout = Instance.new("UIListLayout", holder)
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, LABEL_GAP)

	local keyHolder = Instance.new("Frame")
	keyHolder.LayoutOrder = if keysLast then 2 else 1
	keyHolder.BackgroundTransparency = 1
	keyHolder.AutomaticSize = Enum.AutomaticSize.X
	keyHolder.Size = UDim2.fromOffset(0, CAP_SIZE)
	keyHolder.Parent = holder
	local keyLayout = Instance.new("UIListLayout", keyHolder)
	keyLayout.FillDirection = Enum.FillDirection.Horizontal
	keyLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	keyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	keyLayout.Padding = UDim.new(0, SPACING)

	local keys = if typeof(hint.key) == "table" then hint.key else { hint.key }
	for _, key in keys do
		makeCap(keyHolder, keyName(key))
	end

	local label = Instance.new("TextLabel")
	label.LayoutOrder = if keysLast then 1 else 2
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, CAP_SIZE)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamMedium
	label.TextSize = LABEL_SIZE
	label.TextColor3 = LABEL_COLOR
	label.Text = hint.text
	label.Parent = holder
end

-- An invisible container that lays hints out in a row (the middle) or a column (the sides)
local function makeBar(vertical: boolean, alignment: Enum.HorizontalAlignment): Frame
	local frame = Instance.new("Frame")
	frame.AutomaticSize = Enum.AutomaticSize.XY
	frame.Size = UDim2.new()
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame:SetAttribute("SkinFixed", true)
	frame.Parent = gui

	local layout = Instance.new("UIListLayout", frame)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = alignment
	layout.Padding = UDim.new(0, ROW_SPACING)
	if vertical then
		layout.FillDirection = Enum.FillDirection.Vertical
	else
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.Wraps = true
		-- relayout sets the width; only the height follows the content
		frame.AutomaticSize = Enum.AutomaticSize.Y
	end
	return frame
end

-- How tall the left column is, or is about to be: right after a rebuild its AbsoluteSize can lag
-- behind, so the height its rows add up to counts too
local function leftColumnHeight(): number
	local rows = leftRows * ROW_HEIGHT + math.max(leftRows - 1, 0) * ROW_SPACING
	return math.max(rows, leftBar.AbsoluteSize.Y)
end

-- Puts the columns at the bottom corners, moved inwards only as far as the panels really there need,
-- then fits the middle bar in what is left, wrapping onto more lines when there isn't room for one.
-- It stays centred on the screen for as long as it fits there.
local function relayout()
	local screen = gui.AbsoluteSize.X
	if screen <= 0 then
		return
	end
	-- first, so that the boxes read next are the new ones and nothing is dodged that is about to move
	for _, resize in makeRoom do
		resize()
	end
	local panels = Space.panels(gui)
	local bottom = gui.AbsolutePosition.Y + gui.AbsoluteSize.Y - 16
	local edge = gui.AbsolutePosition.X

	local left = GAP
	if leftBar.Visible then
		local size = Vector2.new(leftBar.AbsoluteSize.X, leftColumnHeight())
		local x = Space.past(panels, edge + LEFT_MARGIN, bottom - size.Y, bottom, size.X, GAP) - edge
		leftBar.Position = UDim2.new(0, x, 1, -16)
		left = x + size.X + GAP
	end

	local right = GAP
	if rightBar.Visible then
		local size = rightBar.AbsoluteSize
		local x = Space.before(panels, edge + screen - RIGHT_MARGIN, bottom - size.Y, bottom, size.X, GAP) - edge
		rightBar.Position = UDim2.new(1, x - screen, 1, -16)
		right = screen - x + size.X + GAP
	end
	-- an empty middle bar takes no room, so nothing is worked out for it
	if not bar.Visible then
		return
	end
	local barHeight = math.max(bar.AbsoluteSize.Y, ROW_HEIGHT)
	left = Space.past(panels, edge + left, bottom - barHeight, bottom, 1, GAP) - edge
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

	bar = makeBar(false, Enum.HorizontalAlignment.Center)
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -16)

	leftBar = makeBar(true, Enum.HorizontalAlignment.Left)
	leftBar.AnchorPoint = Vector2.new(0, 1)
	leftBar.Position = UDim2.new(0, LEFT_MARGIN, 1, -16)

	rightBar = makeBar(true, Enum.HorizontalAlignment.Right)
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

-- Shortest first, so a column widens towards the bottom. Equally wide hints keep the order they
-- were given in (table.sort alone doesn't promise that).
local function byWidth(column: { Hint })
	local width, place = {}, {}
	for index, hint in column do
		width[hint], place[hint] = hintWidth(hint), index
	end
	table.sort(column, function(a, b)
		if width[a] ~= width[b] then
			return width[a] < width[b]
		end
		return place[a] < place[b]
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
	middleWidth = 0
	for index, hint in middle do
		makeHint(hint, bar)
		middleWidth += hintWidth(hint) + (if index > 1 then ROW_SPACING else 0)
	end
	middleWidth += 2 -- rounding must not push the last hint onto a second line
	byWidth(left)
	byWidth(right)
	leftRows = #left
	for _, hint in left do
		makeHint(hint, leftBar)
	end
	for _, hint in right do
		makeHint(hint, rightBar, true)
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

-- How tall the left column is right now (0 when it isn't shown), for a panel that ends above it
function Hints.leftHeight(): number
	return if gui and gui.Enabled and leftBar.Visible then leftColumnHeight() else 0
end

-- `resize` runs before each layout of the hints, for a panel that gets out of their way itself
function Hints.beforeLayout(resize: () -> ())
	table.insert(makeRoom, resize)
end

function Hints.clear(owner: string)
	if lists[owner] then
		lists[owner] = nil
		refresh()
	end
end

return Hints
