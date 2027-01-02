-- Detail Editor: a local Studio plugin for src/shared/Details.luau.
-- Copy this file into your Plugins folder. Needs Rojo synced (it reads ReplicatedStorage.Vehicles).

local Selection = game:GetService("Selection")

local toolbar = plugin:CreateToolbar("Modular Vehicles")
local toggle = toolbar:CreateButton("Detail Editor", "Load, edit and export module details", "")
local widget = plugin:CreateDockWidgetPluginGui(
	"ModularVehiclesDetailEditor",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Left, false, false, 320, 500, 260, 320)
)
widget.Title = "Detail Editor"

local function make(class, parent, properties)
	local object = Instance.new(class)
	for name, value in properties do
		object[name] = value
	end
	object.Parent = parent
	return object
end

local function control(class, text, position, size)
	return make(class, widget, {
		Position = position,
		Size = size,
		BackgroundColor3 = Color3.fromRGB(48, 52, 64),
		BorderSizePixel = 0,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.Gotham,
		TextSize = 14,
		Text = text,
	})
end

local search = control("TextBox", "", UDim2.fromOffset(6, 6), UDim2.new(1, -12, 0, 28))
search.PlaceholderText = "Search items..."
search.ClearTextOnFocus = false
local list = make("ScrollingFrame", widget, {
	Position = UDim2.fromOffset(6, 40),
	Size = UDim2.new(1, -12, 0.55, -40),
	BackgroundColor3 = Color3.fromRGB(30, 32, 40),
	BorderSizePixel = 0,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
})
make("UIListLayout", list, { SortOrder = Enum.SortOrder.Name })
local export = control("TextButton", "Export selected model", UDim2.new(0, 6, 0.55, 6), UDim2.new(1, -12, 0, 28))
local output = control("TextBox", "", UDim2.new(0, 6, 0.55, 40), UDim2.new(1, -12, 0.45, -46))
output.PlaceholderText = "Exported code appears here. Click, Ctrl+A, Ctrl+C."
output.ClearTextOnFocus = false
output.TextEditable = false
output.MultiLine = true
output.TextSize = 11
output.Font = Enum.Font.Code
output.TextXAlignment = Enum.TextXAlignment.Left
output.TextYAlignment = Enum.TextYAlignment.Top
output.ClipsDescendants = true

-- require() caches, so read a fresh copy to see what Rojo has synced since
local function read()
	local folder = game:GetService("ReplicatedStorage"):FindFirstChild("Vehicles")
	assert(folder, "ReplicatedStorage.Vehicles not found: is Rojo connected?")
	local copy = folder:Clone()
	local catalog = require(copy.Catalog)
	local details = require(copy.Details)
	copy:Destroy()
	return catalog, details
end

local function spawnItem(id)
	local catalog, details = read()
	local def = catalog.Items[id]
	local old = workspace:FindFirstChild(id)
	if old and old:GetAttribute("DetailEditor") then
		-- don't throw away unexported edits
		Selection:Set({ old })
		warn(`{id} is already loaded. Delete it first to reload it.`)
		return
	end
	local camera = workspace.CurrentCamera
	local model = make("Model", nil, { Name = id })
	model:SetAttribute("DetailEditor", true)
	local box = make("Part", model, {
		Name = "Box",
		Size = def.Size,
		Color = def.Color,
		Material = def.Material,
		Anchored = true,
		Locked = true,
		CFrame = CFrame.new(camera.CFrame.Position + camera.CFrame.LookVector * 15),
	})
	model.PrimaryPart = box
	for _, spec in details.Items[id] or {} do
		local rotation = spec.Rotation or Vector3.zero
		local part = Instance.new("Part")
		part.Name = "Detail"
		part:SetAttribute("Role", spec.Role) -- kept through export, see client/MarineVisuals
		if spec.Shape then
			part.Shape = spec.Shape
		end
		part.Size = spec.Size
		part.Color = spec.Color or def.Color
		part.Material = spec.Material or def.Material
		part.Anchored = true
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CFrame = box.CFrame
			* CFrame.new(spec.Offset)
			* CFrame.Angles(math.rad(rotation.X), math.rad(rotation.Y), math.rad(rotation.Z))
		part.Parent = model
	end
	model.Parent = workspace
	Selection:Set({ model })
end

local function number(x)
	return tostring(math.round(x * 1000) / 1000)
end

local function vector(a)
	return `Vector3.new({number(a.X)}, {number(a.Y)}, {number(a.Z)})`
end

-- the selected model, or the one holding the selected part
local function selectedModel()
	local object = Selection:Get()[1]
	while object and object ~= workspace do
		if object:IsA("Model") and object:FindFirstChild("Box") then
			return object
		end
		object = object.Parent
	end
	return nil
end

local function exportModel()
	local model = selectedModel()
	if not model then
		output.Text = "Select a model that has a part called Box."
		return
	end
	local box = model.Box
	local lines = { `Items.{model.Name} = \{` }
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") or part == box then
			continue
		end
		if part:IsA("MeshPart") or part:IsA("UnionOperation") then
			warn(`Skipped {part.Name}: meshes and unions can't go in Details`)
			continue
		end
		local relative = box.CFrame:ToObjectSpace(part.CFrame)
		local x, y, z = relative:ToEulerAnglesXYZ()
		local fields = { `Size = {vector(part.Size)}`, `Offset = {vector(relative.Position)}` }
		local rotation = Vector3.new(math.deg(x), math.deg(y), math.deg(z))
		if rotation.Magnitude > 0.01 then
			table.insert(fields, `Rotation = {vector(rotation)}`)
		end
		-- left out when the same as the box, so the detail keeps following the module's own
		if part.Color ~= box.Color then
			local c = part.Color
			table.insert(fields, `Color = Color3.fromRGB({number(c.R * 255)}, {number(c.G * 255)}, {number(c.B * 255)})`)
		end
		if part.Material ~= box.Material then
			table.insert(fields, `Material = {part.Material}`)
		end
		local shape = if part:IsA("WedgePart") then "Wedge"
			elseif part:IsA("CornerWedgePart") then "CornerWedge"
			elseif part:IsA("Part") and part.Shape ~= Enum.PartType.Block then part.Shape.Name
			else nil
		if shape then
			table.insert(fields, `Shape = Enum.PartType.{shape}`)
		end
		local role = part:GetAttribute("Role")
		if role then
			table.insert(fields, `Role = "{role}"`)
		end
		table.insert(lines, `\t\{ {table.concat(fields, ", ")} },`)
	end
	table.insert(lines, "}")
	output.Text = table.concat(lines, "\n")
	print(output.Text)
end

local buttons = {}
local function fill()
	for _, button in buttons do
		button:Destroy()
	end
	table.clear(buttons)
	local catalog, details = read()
	local query = string.lower(search.Text)
	for id, def in catalog.Items do
		if string.find(string.lower(`{def.Name} {id}`), query, 1, true) then
			local button = make("TextButton", list, {
				Name = id,
				Size = UDim2.new(1, -10, 0, 24),
				BackgroundTransparency = 1,
				TextColor3 = Color3.new(1, 1, 1),
				TextXAlignment = Enum.TextXAlignment.Left,
				Font = Enum.Font.Gotham,
				TextSize = 13,
				Text = `  {def.Name} ({id}){if details.Items[id] then "  •" else ""}`,
			})
			button.Activated:Connect(function()
				spawnItem(id)
			end)
			table.insert(buttons, button)
		end
	end
end

search:GetPropertyChangedSignal("Text"):Connect(fill)
export.Activated:Connect(exportModel)
toggle.Click:Connect(function()
	widget.Enabled = not widget.Enabled
	if widget.Enabled then
		fill()
	end
end)
if widget.Enabled then
	fill()
end
