--[[
	Skin
	Lets the whole UI be redesigned in Studio. The screens are still built by their own scripts; this
	then applies your design on top. See docs/UI.md.

	Every piece of UI gets a "SkinId" attribute as it appears. In a Studio playtest, F2 gathers the
	screens into ReplicatedStorage.VehicleDesign. Copy that folder into StarterGui and edit it: pieces
	are matched by SkinId, so names, positions and parents are free to change.

	  * only what you changed is applied, so sizes and positions the scripts animate keep working
	  * pieces you add (frames, images, outlines) are copied into the live UI
	  * colours a script switches to (a selected button, a warning) still show
]]

local Skin = {}

local FOLDER = "VehicleDesign"
local ID = "SkinId"
local IGNORE = { TouchGui = true, BubbleChat = true, Chat = true, Freecam = true }

-- what a design may change. Text, images set by the scripts and Visible belong to the scripts.
local PROPERTIES = {
	GuiObject = {
		"AnchorPoint", "Position", "Size", "AutomaticSize", "Rotation", "ZIndex", "LayoutOrder", "ClipsDescendants",
		"BackgroundColor3", "BackgroundTransparency", "BorderSizePixel", "BorderColor3",
	},
	TextLabel = { "TextColor3", "TextSize", "Font", "TextScaled", "TextWrapped", "TextTransparency", "TextStrokeTransparency", "TextStrokeColor3", "TextXAlignment", "TextYAlignment" },
	TextButton = { "TextColor3", "TextSize", "Font", "TextScaled", "TextWrapped", "TextTransparency", "TextStrokeTransparency", "TextStrokeColor3", "TextXAlignment", "TextYAlignment", "AutoButtonColor" },
	TextBox = { "TextColor3", "TextSize", "Font", "TextScaled", "TextWrapped", "TextTransparency", "TextXAlignment", "TextYAlignment", "PlaceholderColor3" },
	ImageLabel = { "ImageColor3", "ImageTransparency" },
	ImageButton = { "ImageColor3", "ImageTransparency" },
	ScrollingFrame = { "ScrollBarThickness", "ScrollBarImageColor3" },
	UICorner = { "CornerRadius" },
	UIStroke = { "Color", "Thickness", "Transparency", "Enabled" },
	UIPadding = { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" },
	UIListLayout = { "Padding", "FillDirection", "HorizontalAlignment", "VerticalAlignment", "SortOrder" },
	UIGridLayout = { "CellSize", "CellPadding", "FillDirection", "FillDirectionMaxCells", "HorizontalAlignment", "VerticalAlignment" },
	UIScale = { "Scale" },
}
-- scripts switch these to show state, so the design's value stands in only for the original one
local STATEFUL = { BackgroundColor3 = true, TextColor3 = true, ImageColor3 = true }

local exporting = false -- while true, watched properties may hold the script's values

local function read(element: any, property: string): any
	local ok, value = pcall(function()
		return element[property]
	end)
	return if ok then value else nil
end

local originals = setmetatable({}, { __mode = "k" }) -- live element -> { property = value the script gave it }

local function propertiesOf(element: Instance): { string }
	local out = {}
	for class, list in PROPERTIES do
		if element:IsA(class) then
			table.move(list, 1, #list, #out + 1, out)
		end
	end
	return out
end

local function skinnable(element: Instance): boolean
	return element:IsA("GuiObject") or element:IsA("UIBase")
end

-- a key that survives a restart: what it is, what it says, and which one of those it is
local function identify(element: Instance, parent: Instance): string
	local base = element.ClassName
	if element:IsA("TextButton") or element:IsA("TextLabel") then
		-- drop key hints, numbers and the value after a colon ("Grid: 1 [H]" -> "grid")
		local words = (element :: any).Text:gsub("%b[]", ""):gsub(":.*", ""):gsub("[%d%p]", ""):lower():gsub("%s+", " "):match("^%s*(.-)%s*$")
		if words ~= "" and #words <= 30 then
			base ..= `'{words}'`
		end
	end
	local prefix = `{parent:GetAttribute(ID) or ""}/{base}#`
	local n = 1
	for _, sibling in parent:GetChildren() do
		local id = sibling ~= element and sibling:GetAttribute(ID)
		if type(id) == "string" and string.sub(id, 1, #prefix) == prefix then
			n += 1
		end
	end
	return prefix .. n
end

-- the designed element for a live one; extra rows of a list copy the first row's look
function Skin.find(index: { [string]: Instance }, id: string): Instance?
	return index[id] or index[(id:gsub("#%d+", "#1"))]
end

function Skin.index(design: Instance): { [string]: Instance }
	local out = {}
	for _, element in design:GetDescendants() do
		local id = element:GetAttribute(ID)
		if type(id) == "string" then
			out[id] = element
		end
	end
	return out
end

local function watch(live: any, property: string, value: any)
	local original = originals[live][property]
	pcall(function()
		live:GetPropertyChangedSignal(property):Connect(function()
			local now = live[property]
			if not exporting and now ~= value and (not STATEFUL[property] or now == original) then
				live[property] = value
			end
		end)
	end)
end

-- Scripts mark what they lay out themselves:
--   SkinRow    a row of a list that is rebuilt as things change: it and its contents take looks only
--   SkinFixed  a panel the script places and fills: it keeps its place, parent and layout
--   SkinMoves  the script positions it (and reads the design's position itself, if it wants to)
local PLACEMENT = { AnchorPoint = true, Position = true, Size = true, AutomaticSize = true, LayoutOrder = true }

local function inRow(element: Instance?): boolean
	while element do
		if element:GetAttribute("SkinRow") then
			return true
		end
		element = element.Parent
	end
	return false
end

local function fixed(element: Instance): boolean
	return element:GetAttribute("SkinFixed") == true or inRow(element)
end

-- For SkinMoves panels that sit at the bottom middle by default: the designed element, if the design
-- moved it away from there (a change to the Y offset alone doesn't count), else nil
function Skin.moved(live: Instance, screenName: string): GuiObject?
	local design = game:GetService("StarterGui"):FindFirstChild(FOLDER)
	local screen = design and design:FindFirstChild(screenName)
	local id = live:GetAttribute(ID)
	for _, element in if screen and id then screen:GetDescendants() else {} do
		if element:IsA("GuiObject") and element:GetAttribute(ID) == id then
			local x, y = element.Position.X, element.Position.Y
			local moved = element.AnchorPoint ~= Vector2.new(0.5, 1) or x ~= UDim.new(0.5, 0) or y.Scale ~= 1
			return if moved then element else nil
		end
	end
	return nil
end

-- apply one designed element to its live one
function Skin.apply(live: any, design: any)
	local placed = fixed(live)
	local moves = live:GetAttribute("SkinMoves") == true
	for _, property in propertiesOf(live) do
		if (placed and PLACEMENT[property]) or (moves and (property == "Position" or property == "AnchorPoint")) then
			continue
		end
		local value = read(design, property)
		if value ~= nil and value ~= originals[live][property] then
			live[property] = value
			watch(live, property, value)
		end
	end
	Skin.decorate(live, design)
end

-- pieces added in the design (no SkinId) are copied in
function Skin.decorate(live: Instance, design: Instance)
	for _, extra in design:GetChildren() do
		if skinnable(extra) and not extra:GetAttribute(ID) then
			local copy = extra:Clone()
			copy:SetAttribute(ID, "added") -- so it is neither tagged nor exported as a script's own
			copy:SetAttribute("SkinAdded", true)
			copy.Parent = live
		end
	end
end

-- tag everything under a screen, parents before children; returns the new elements
function Skin.tag(element: Instance, found: { Instance }?): { Instance }
	local new = found or {}
	for _, child in element:GetChildren() do
		if skinnable(child) then
			if not child:GetAttribute(ID) then
				child:SetAttribute(ID, identify(child, element))
				local values = {}
				for _, property in propertiesOf(child) do
					values[property] = read(child, property)
				end
				originals[child] = values
				table.insert(new, child)
			end
			Skin.tag(child, new)
		end
	end
	return new
end

-- tag what is new on a screen and apply the design to it
function Skin.dress(screen: Instance, design: Instance?)
	local new = Skin.tag(screen)
	if not design or #new == 0 then
		return
	end
	local index = Skin.index(design)
	local live = Skin.index(screen)
	if not screen:GetAttribute("SkinDecorated") then
		screen:SetAttribute("SkinDecorated", true)
		Skin.decorate(screen, design)
	end
	for _, element in new do
		local wanted: any = Skin.find(index, element:GetAttribute(ID))
		if wanted then
			Skin.apply(element, wanted)
			-- moved to another parent in the design (within the same screen)?
			local parent = wanted.Parent
			local id = parent and parent:GetAttribute(ID)
			local target = if parent == design then screen elseif id then live[id] else nil
			if target and target ~= element.Parent and target ~= element and not fixed(element) and not element:GetAttribute("SkinMoves") then
				local home = element.Parent :: Instance
				element.Parent = target
				-- it still goes when the panel it came from, or the list it was a row of, is rebuilt
				local base = (element:GetAttribute(ID) :: string):gsub("#%d+$", "")
				pcall(function()
					home.Destroying:Connect(function()
						element:Destroy()
					end)
					home.ChildRemoved:Connect(function(removed)
						local id = removed:GetAttribute(ID)
						if type(id) == "string" and (id:gsub("#%d+$", "")) == base then
							element:Destroy()
						end
					end)
				end)
			end
		end
	end
	-- a layout, corner or outline removed in the design is removed here too
	for _, element in new do
		local parent = element.Parent
		if element:IsA("UIBase") and parent and not fixed(parent) then
			local wanted = if parent == screen then design else Skin.find(index, parent:GetAttribute(ID) or "")
			if wanted and not Skin.find(index, element:GetAttribute(ID) :: string) then
				element.Parent = nil
			end
		end
	end
end

-- a clean copy of the screens as the scripts made them, to design from
function Skin.export(screens: { Instance }): Folder
	local folder = Instance.new("Folder")
	folder.Name = FOLDER
	exporting = true
	for _, screen in screens do
		-- the scripts' own values go back on for the copy, then the current ones are restored
		local current = {}
		for _, element: any in screen:GetDescendants() do
			if originals[element] then
				current[element] = {}
				for property, value in originals[element] do
					current[element][property] = element[property]
					element[property] = value
				end
			end
		end
		local copy = screen:Clone()
		for _, extra in copy:GetDescendants() do
			if extra:GetAttribute("SkinAdded") then
				extra:Destroy()
			end
		end
		if copy:IsA("ScreenGui") then
			copy.Enabled = true -- so it shows while you edit it
		end
		copy.Parent = folder
		for element: any, values in current do
			for property, value in values do
				element[property] = value
			end
		end
	end
	exporting = false
	return folder
end

function Skin.start()
	local Players = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local StarterGui = game:GetService("StarterGui")
	local UserInputService = game:GetService("UserInputService")
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local folder = StarterGui:FindFirstChild(FOLDER)
	local screens: { [Instance]: boolean } = {}

	local function switchOff(screen: Instance)
		if screen:IsA("ScreenGui") then
			screen.Enabled = false
		end
	end
	local function take(child: Instance)
		if child.Name == FOLDER then
			-- Roblox gives the player a copy of the design, which must not show on screen
			child.ChildAdded:Connect(switchOff)
			for _, screen in child:GetChildren() do
				switchOff(screen)
			end
			return
		end
		if not child:IsA("ScreenGui") or IGNORE[child.Name] then
			return
		end
		screens[child] = true
		local queued = false
		local function dress()
			if queued then
				return
			end
			queued = true
			task.defer(function() -- once the script has finished building it
				queued = false
				Skin.dress(child, folder and folder:FindFirstChild(child.Name))
			end)
		end
		child.DescendantAdded:Connect(dress)
		child.Destroying:Connect(function()
			screens[child] = nil
		end)
		dress()
	end
	playerGui.ChildAdded:Connect(take)
	for _, child in playerGui:GetChildren() do
		take(child)
	end

	if RunService:IsStudio() then
		UserInputService.InputBegan:Connect(function(input)
			if input.KeyCode ~= Enum.KeyCode.F2 then
				return
			end
			-- ReplicatedStorage, so the copy doesn't draw over the game
			local storage = game:GetService("ReplicatedStorage")
			local old = storage:FindFirstChild(FOLDER)
			if old then
				old:Destroy()
			end
			local list = {}
			for screen in screens do
				table.insert(list, screen)
			end
			Skin.export(list).Parent = storage
			print(`Skin: copied {#list} screens into ReplicatedStorage.{FOLDER}`)
		end)
	end
end

return Skin
