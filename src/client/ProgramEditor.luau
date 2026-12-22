--[[
	ProgramEditor
	The window for writing a Computer module's program, opened from the Properties tab. The text is
	checked as you type (the same compiler that runs it); Save sends it to the server, which keeps it
	in the part's Code attribute, so blueprints save it too.

	  ProgramEditor.open(part)
	  ProgramEditor.hide()      -- unsaved text is kept for this part until you leave
	  ProgramEditor.check()     -- every frame: closes when the part is gone
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Program = require(Shared.Program)
local Remotes = require(Shared.Remotes)

local ComputerDocs = require(script.Parent.ComputerDocs)

local ProgramEditor = {}


local BACK = Color3.fromRGB(24, 26, 33)
local FIELD = Color3.fromRGB(32, 35, 44)
local NORMAL = Color3.fromRGB(48, 52, 64)
local CHOSEN = Color3.fromRGB(70, 130, 220)
local GOOD = Color3.fromRGB(90, 220, 130)
local BAD = Color3.fromRGB(255, 130, 110)

local gui: ScreenGui?
local box: TextBox
local status: TextLabel
local current: BasePart? = nil
local drafts: { [BasePart]: string } = setmetatable({}, { __mode = "k" }) :: any

local function check()
	local _, message = Program.compile(box.Text)
	local count = `{#box.Text}/{Config.Computer.MaxSource}`
	status.Text = if message then `{message}  ({count})` else `No errors  ({count})`
	status.TextColor3 = if message then BAD else GOOD
end

local function corner(item: Instance)
	Instance.new("UICorner", item).CornerRadius = UDim.new(0, 8)
end

local function button(parent: Instance, text: string, x: number, activated: () -> ())
	local item = Instance.new("TextButton")
	item.AnchorPoint = Vector2.new(0, 1)
	item.Position = UDim2.new(0, x, 1, -10)
	item.Size = UDim2.fromOffset(100, 30)
	item.BackgroundColor3 = NORMAL
	item.BorderSizePixel = 0
	item.Font = Enum.Font.GothamMedium
	item.TextSize = 14
	item.TextColor3 = Color3.new(1, 1, 1)
	item.Text = text
	item.Parent = parent
	corner(item)
	item.Activated:Connect(activated)
end

local function scroller(parent: Instance, position: UDim2, size: UDim2): ScrollingFrame
	local frame = Instance.new("ScrollingFrame")
	frame.Position = position
	frame.Size = size
	frame.BackgroundColor3 = FIELD
	frame.BorderSizePixel = 0
	frame.ScrollBarThickness = 6
	frame.CanvasSize = UDim2.new()
	frame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	frame.ScrollingDirection = Enum.ScrollingDirection.Y
	frame.Parent = parent
	corner(frame)
	return frame
end

local function code(item: TextBox)
	item.Size = UDim2.new(1, -12, 0, 0)
	item.Position = UDim2.fromOffset(6, 4)
	item.AutomaticSize = Enum.AutomaticSize.Y
	item.BackgroundTransparency = 1
	item.Font = Enum.Font.Code
	item.TextSize = 14
	item.TextColor3 = Color3.fromRGB(225, 230, 240)
	item.TextWrapped = true
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.TextYAlignment = Enum.TextYAlignment.Top
end

-- Adds an example below what is already written
local function add(example: string)
	box.Text = if box.Text == "" then example else `{box.Text}\n\n{example}`
end

local function escape(text: string): string
	return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- One block of a help page (see ComputerDocs), stacked in `parent` in order
local function docBlock(parent: Instance, order: number, block: { any })
	local kind = block[1]
	local item = Instance.new("TextLabel")
	item.LayoutOrder = order
	item.Size = UDim2.new(1, 0, 0, 0)
	item.AutomaticSize = Enum.AutomaticSize.Y
	item.BackgroundTransparency = 1
	item.BorderSizePixel = 0
	item.Font = Enum.Font.Gotham
	item.TextSize = 14
	item.TextColor3 = Color3.fromRGB(215, 220, 230)
	item.TextWrapped = true
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.TextYAlignment = Enum.TextYAlignment.Top
	item.Text = block[2]

	if kind == "head" then
		item.Font = Enum.Font.GothamBold
		item.TextSize = 15
		item.TextColor3 = Color3.fromRGB(130, 170, 240)
	elseif kind == "term" then
		item.RichText = true
		item.Text = `<font face="Code" color="#8fd8ff">{escape(block[2])}</font>\n{escape(block[3])}`
	elseif kind == "code" then
		item.Font = Enum.Font.Code
		item.TextSize = 13
		item.BackgroundColor3 = BACK
		item.BackgroundTransparency = 0
		local padding = Instance.new("UIPadding", item)
		padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6)
		padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
		corner(item)
	end
	item.Parent = parent

	if kind == "code" and block[3] then
		local use = Instance.new("TextButton")
		use.LayoutOrder = order + 1
		use.Size = UDim2.new(1, 0, 0, 26)
		use.BackgroundColor3 = NORMAL
		use.BorderSizePixel = 0
		use.Font = Enum.Font.GothamMedium
		use.TextSize = 13
		use.TextColor3 = Color3.new(1, 1, 1)
		use.Text = "Add to my program"
		use.Parent = parent
		corner(use)
		use.Activated:Connect(function()
			add(block[2])
		end)
	end
end

-- The help beside the editor: a row of tabs over one scrolling page
local function buildHelp(parent: Frame)
	local area = Instance.new("Frame")
	area.Position = UDim2.new(0.6, 5, 0, 10)
	area.Size = UDim2.new(0.4, -15, 1, -84)
	area.BackgroundTransparency = 1
	area.Parent = parent

	local tabs = Instance.new("Frame")
	tabs.Size = UDim2.new(1, 0, 0, 58)
	tabs.BackgroundTransparency = 1
	tabs.Parent = area
	local grid = Instance.new("UIGridLayout", tabs)
	grid.CellSize = UDim2.new(1 / 3, -4, 0, 26)
	grid.CellPadding = UDim2.fromOffset(4, 4)
	grid.SortOrder = Enum.SortOrder.LayoutOrder

	local pages, buttons = {}, {}
	local function show(index: number)
		for other, page in pages do
			page.Visible = other == index
			buttons[other].BackgroundColor3 = if other == index then CHOSEN else NORMAL
		end
	end

	for index, doc in ComputerDocs do
		local tab = Instance.new("TextButton")
		tab.LayoutOrder = index
		tab.BorderSizePixel = 0
		tab.Font = Enum.Font.GothamMedium
		tab.TextSize = 13
		tab.TextColor3 = Color3.new(1, 1, 1)
		tab.Text = doc.title
		tab.Parent = tabs
		corner(tab)
		tab.Activated:Connect(function()
			show(index)
		end)
		buttons[index] = tab

		local page = scroller(area, UDim2.fromOffset(0, 62), UDim2.new(1, 0, 1, -62))
		local list = Instance.new("UIListLayout", page)
		list.Padding = UDim.new(0, 8)
		list.SortOrder = Enum.SortOrder.LayoutOrder
		local padding = Instance.new("UIPadding", page)
		padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
		padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 8), UDim.new(0, 12)
		for order, block in doc.blocks do
			docBlock(page, order * 2, block) -- the gaps are for the "Add" buttons
		end
		pages[index] = page
	end
	show(1)
end

local function build()
	local screen = Instance.new("ScreenGui")
	screen.Name = "VehicleProgramEditor"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 10
	screen.Enabled = false
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = screen

	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(0.7, 0.75)
	frame.BackgroundColor3 = BACK
	frame.BorderSizePixel = 0
	frame.Active = true -- clicks must not fall through to the build tools
	frame.Parent = screen
	corner(frame)

	local editor = scroller(frame, UDim2.fromOffset(10, 10), UDim2.new(0.6, -15, 1, -84))
	box = Instance.new("TextBox")
	code(box)
	box.Size = UDim2.new(1, -12, 1, -8) -- clickable over the whole area, growing as the text does
	box.MultiLine = true
	box.ClearTextOnFocus = false
	box.PlaceholderText = "-- write your program here\n-- new to this? see the Start tab on the right"
	box.Text = ""
	box.Parent = editor
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if current then
			drafts[current] = box.Text
		end
		check()
	end)

	buildHelp(frame)

	status = Instance.new("TextLabel")
	status.AnchorPoint = Vector2.new(0, 1)
	status.Position = UDim2.new(0, 10, 1, -46)
	status.Size = UDim2.new(1, -20, 0, 24)
	status.BackgroundTransparency = 1
	status.Font = Enum.Font.Gotham
	status.TextSize = 13
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.TextTruncate = Enum.TextTruncate.AtEnd
	status.Parent = frame

	button(frame, "Save", 10, function()
		if current and #box.Text <= Config.Computer.MaxSource then
			Remotes.SetProgram:FireServer(current, box.Text)
		end
	end)
	button(frame, "Revert", 118, function()
		if current then
			box.Text = current:GetAttribute("Code") or ""
		end
	end)
	button(frame, "Close", 226, function()
		ProgramEditor.hide()
	end)
end

function ProgramEditor.open(part: BasePart)
	if not gui then
		build()
	end
	current = nil -- so that filling the box doesn't count as an edit
	box.Text = drafts[part] or part:GetAttribute("Code") or ""
	current = part
	check();
	(gui :: ScreenGui).Enabled = true
end

function ProgramEditor.hide()
	if gui and gui.Enabled then
		gui.Enabled = false
		box:ReleaseFocus()
	end
	current = nil
end

function ProgramEditor.check()
	if current and not current:IsDescendantOf(workspace) then
		ProgramEditor.hide()
	end
end

return ProgramEditor
