--[[
	PartPicker
	A window with every part: category tabs (Catalog.Categories) and a search box. Pure view: picking
	a part closes the window and calls onPick with its catalog id.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage:WaitForChild("Vehicles").Catalog)
local PartInfo = require(script.Parent.PartInfo)

local PartPicker = {}
PartPicker.__index = PartPicker

local BACKGROUND = Color3.fromRGB(24, 26, 33)
local NORMAL = Color3.fromRGB(48, 52, 64)
local SELECTED = Color3.fromRGB(70, 130, 220)

local function make(class: string, parent: Instance, properties: { [string]: any }): any
	local object = Instance.new(class)
	for name, value in properties do
		(object :: any)[name] = value
	end
	object.Parent = parent
	return object
end

local function button(parent: Instance, text: string, onClick: () -> ()): TextButton
	local new = make("TextButton", parent, {
		BackgroundColor3 = NORMAL,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1),
		Text = text,
	})
	make("UICorner", new, { CornerRadius = UDim.new(0, 6) })
	new.Activated:Connect(onClick)
	return new
end

-- buildGui: the builder's ScreenGui, so the window hides along with it
function PartPicker.new(buildGui: ScreenGui, onPick: (string) -> ())
	local self = setmetatable({ buttons = {}, tabs = {}, category = Catalog.Categories[1] }, PartPicker)

	-- its own ScreenGui, above the side panel but under the part tooltips
	local gui = make("ScreenGui", buildGui.Parent :: Instance, {
		Name = "VehiclePartPicker",
		ResetOnSpawn = false,
		DisplayOrder = 4,
		Enabled = false,
	})
	self.gui = gui

	-- a TextButton, so clicks on it never fall through and place a part behind it
	local window = make("TextButton", gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.6, 0.7),
		BackgroundColor3 = BACKGROUND,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
	})
	make("UICorner", window, { CornerRadius = UDim.new(0, 12) })
	make("UISizeConstraint", window, { MinSize = Vector2.new(420, 320), MaxSize = Vector2.new(720, 520) })

	local search = make("TextBox", window, {
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.new(1, -64, 0, 30),
		BackgroundColor3 = NORMAL,
		BorderSizePixel = 0,
		Font = Enum.Font.Gotham,
		TextSize = 14,
		TextColor3 = Color3.new(1, 1, 1),
		PlaceholderText = "Search parts...",
		Text = "",
		ClearTextOnFocus = false,
	})
	make("UICorner", search, { CornerRadius = UDim.new(0, 6) })
	self.search = search

	local exit = button(window, "X", function()
		self:setOpen(false)
	end)
	exit.Position = UDim2.new(1, -42, 0, 12)
	exit.Size = UDim2.fromOffset(30, 30)

	local tabs = make("Frame", window, {
		Position = UDim2.fromOffset(12, 50),
		Size = UDim2.new(0, 100, 1, -62),
		BackgroundTransparency = 1,
	})
	make("UIListLayout", tabs, { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder })
	for order, category in Catalog.Categories do
		local tab = button(tabs, category.name, function()
			self.category = category
			search.Text = ""
			self:_refresh()
		end)
		tab.Size = UDim2.new(1, 0, 0, 28)
		tab.LayoutOrder = order
		self.tabs[category] = tab
	end

	local list = make("ScrollingFrame", window, {
		Position = UDim2.fromOffset(122, 50),
		Size = UDim2.new(1, -134, 1, -62),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		VerticalScrollBarInset = Enum.ScrollBarInset.Always,
	})
	make("UIGridLayout", list, {
		CellSize = UDim2.new(1 / 3, -6, 0, 36),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	self.list = list

	local order = 0
	for _, category in Catalog.Categories do
		for _, id in category.ids do
			local item = Catalog.Items[id]
			if item and not self.buttons[id] then
				order += 1
				local part = button(list, item.Name, function()
					self:setOpen(false)
					onPick(id)
				end)
				part.LayoutOrder = order
				part.TextWrapped = true
				PartInfo.bind(part, id)
				-- what the search box looks through
				local words = string.lower(`{item.Name} {id} {category.name}`)
				self.buttons[id] = { button = part, category = category, words = words }
			end
		end
	end

	search:GetPropertyChangedSignal("Text"):Connect(function()
		self:_refresh()
	end)
	self:_refresh()
	return self
end

-- A search looks through every category; an empty box shows the chosen tab
function PartPicker:_refresh()
	local query = string.lower(self.search.Text)
	for _, entry in self.buttons do
		entry.button.Visible = if query == ""
			then entry.category == self.category
			else string.find(entry.words, query, 1, true) ~= nil
	end
	for category, tab in self.tabs do
		tab.BackgroundColor3 = if query == "" and category == self.category then SELECTED else NORMAL
	end
	self.list.CanvasPosition = Vector2.zero
	PartInfo.hideTooltip()
end

function PartPicker:isOpen(): boolean
	return self.gui.Enabled
end

function PartPicker:setOpen(open: boolean)
	if open == self.gui.Enabled then
		return
	end
	self.gui.Enabled = open
	if open then
		self.search.Text = ""
	else
		self.search:ReleaseFocus()
		PartInfo.hideTooltip()
	end
end

function PartPicker:setSelected(id: string?)
	for other, entry in self.buttons do
		entry.button.BackgroundColor3 = if other == id then SELECTED else NORMAL
	end
end

return PartPicker
