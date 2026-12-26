-- Road Builder: a Studio plugin that lays roads through waypoints. See docs/ROADS.md.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local Selection = game:GetService("Selection")

local Ground = require(script.Ground)
local Road = require(script.Road)

local toolbar = plugin:CreateToolbar("Road Builder")
local toggle = toolbar:CreateButton("Road Builder", "Lay roads through waypoints", "")
local widget = plugin:CreateDockWidgetPluginGui(
	"ModularVehiclesRoadBuilder",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 280, 560, 240, 320)
)
widget.Title = "Road Builder"

local current: Model? = nil
local adding = false
local busy = false
local dirty = true
local connections: { RBXScriptConnection } = {}
local refresh: () -> ()

----------------------------------------------------------------------------------------------- panel

local panel = Instance.new("ScrollingFrame")
panel.Size = UDim2.fromScale(1, 1)
panel.BackgroundColor3 = Color3.fromRGB(30, 32, 40)
panel.BorderSizePixel = 0
panel.CanvasSize = UDim2.new()
panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
panel.ScrollBarThickness = 6
panel.Parent = widget
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 4)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = panel

local order = 0
local function control(class: string, text: string, height: number?): any
	order += 1
	local object = Instance.new(class) :: any
	object.LayoutOrder = order
	object.Size = UDim2.new(1, -10, 0, height or 28)
	object.BackgroundColor3 = Color3.fromRGB(48, 52, 64)
	object.BorderSizePixel = 0
	object.TextColor3 = Color3.new(1, 1, 1)
	object.Font = Enum.Font.Gotham
	object.TextSize = 14
	object.TextWrapped = true
	object.Text = text
	object.Parent = panel
	return object
end

local title = control("TextLabel", "", 24)
local status = control("TextLabel", "Press New road, then Add waypoints.", 56)

local function say(text: string)
	status.Text = text
end

-- every change to the place goes through here, so Ctrl+Z undoes it in one step
local function record(name: string, action: () -> ())
	if busy then
		return
	end
	local recording = ChangeHistoryService:TryBeginRecording(name)
	if not recording then
		say("Studio is busy with another change. Try again.")
		return
	end
	busy = true
	local ok, problem = pcall(action)
	busy = false
	ChangeHistoryService:FinishRecording(
		recording,
		if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
	)
	if not ok then
		warn(problem)
		say(`Failed: {problem}`)
	end
	refresh()
end

local function selectedWaypoint(): BasePart?
	local object = Selection:Get()[1]
	if current and object and object.Parent == current:FindFirstChild("Waypoints") then
		return object :: BasePart
	end
	return nil
end

local function button(text: string, onClick: () -> ()): TextButton
	local object = control("TextButton", text)
	object.Activated:Connect(onClick)
	return object
end

-- a labelled number box
local function field(label: string, onEnter: (number) -> ()): TextBox
	control("TextLabel", label, 16).BackgroundTransparency = 1
	local box = control("TextBox", "", 24)
	box.ClearTextOnFocus = false
	box.FocusLost:Connect(function()
		local value = tonumber(box.Text)
		if value then
			onEnter(value)
		else
			refresh()
		end
	end)
	return box
end

local setAdding: (boolean) -> ()

button("New road", function()
	record("New road", function()
		current = Road.new()
		Selection:Set({ current })
	end)
	setAdding(true)
end)

local addButton = button("Add waypoints", function()
	setAdding(not adding)
end)

button("Insert point after selected", function()
	local marker, road = selectedWaypoint(), current
	if not marker or not road then
		say("Select a waypoint first.")
		return
	end
	record("Insert waypoint", function()
		local markers = Road.waypoints(road)
		local i = table.find(markers, marker) :: number
		local after = markers[i + 1] or (road:GetAttribute("Loop") and markers[1])
		if not after then
			say("That is the last point: use Add waypoints.")
			return
		end
		local a = marker:GetAttribute("Order")
		local b = markers[i + 1] and markers[i + 1]:GetAttribute("Order") or a + 1
		local new = Road.addWaypoint(road, (marker.Position + after.Position) / 2, (a + b) / 2)
		Selection:Set({ new })
		say("Now drag the new point with Studio's Move tool.")
	end)
end)

button("Fixed height on / off (selected)", function()
	local marker = selectedWaypoint()
	if not marker then
		say("Select a waypoint first.")
		return
	end
	record("Fixed height", function()
		marker:SetAttribute("Fixed", not marker:GetAttribute("Fixed") or nil)
		Road.color(marker)
		say(if marker:GetAttribute("Fixed") then "Blue: the road goes through this exact height." else "Orange: follows the ground.")
	end)
end)

local pointWidth = field("Width at selected point (0 = road's)", function(value)
	local marker = selectedWaypoint()
	if marker then
		record("Point width", function()
			marker:SetAttribute("Width", if value > 0 then math.clamp(value, 6, 80) else nil)
		end)
	else
		say("Select a waypoint first.")
	end
end)

local styleButton = button("", function()
	local road = current
	if road then
		record("Road style", function()
			local i = table.find(Road.StyleNames, road:GetAttribute("Style")) or 0
			road:SetAttribute("Style", Road.StyleNames[i % #Road.StyleNames + 1])
		end)
	end
end)

local boxes: { [string]: TextBox } = {}
for _, info in Road.Numbers do
	boxes[info.name] = field(info.label, function(value)
		local road = current
		if road then
			record(info.label, function()
				road:SetAttribute(info.name, math.clamp(value, info.min, info.max))
			end)
		end
	end)
end

local flags: { { name: string, on: string, off: string, button: TextButton } } = {}
for _, info in {
	{ name = "Loop", on = "Loop: closed circuit", off = "Loop: open road" },
	{ name = "Sculpt", on = "Terrain: shape it to the road", off = "Terrain: don't touch" },
	{ name = "Cut", on = "Hills: cut through them", off = "Hills: go over them" },
	{ name = "Rails", on = "Guard rails on drops: on", off = "Guard rails on drops: off" },
} do
	local object = button("", function()
		local road = current
		if road then
			record(info.name, function()
				road:SetAttribute(info.name, not road:GetAttribute(info.name))
			end)
		end
	end)
	table.insert(flags, { name = info.name, on = info.on, off = info.off, button = object })
end

local buildButton = button("BUILD ROAD", function()
	local road = current
	if road then
		setAdding(false)
		say("Building...")
		record("Build road", function()
			say(Road.build(road))
			Road.showMarkers(true)
		end)
	end
end)
buildButton.BackgroundColor3 = Color3.fromRGB(40, 110, 70)

button("Unbuild (restores terrain)", function()
	local road = current
	if road then
		record("Unbuild road", function()
			Road.unbuild(road)
			say("Removed. The waypoints are still there.")
		end)
	end
end)

--------------------------------------------------------------------------------------------- preview

local function lines(color: Color3): WireframeHandleAdornment
	local adornment = Instance.new("WireframeHandleAdornment")
	adornment.Name = "RoadBuilderPreview"
	adornment.Adornee = workspace.Terrain
	adornment.AlwaysOnTop = true
	adornment.Color3 = color
	adornment.Archivable = false
	adornment.Parent = CoreGui
	return adornment
end

local preview = lines(Color3.fromRGB(255, 220, 80))
local bridges = lines(Color3.fromRGB(80, 190, 255))

local function draw()
	preview:Clear()
	bridges:Clear()
	local road = current
	if not widget.Enabled or not road or not road.Parent then
		return
	end
	local samples, loop = Road.path(road)
	for i = 1, if loop then #samples else #samples - 1 do
		local a, b = samples[i], samples[i % #samples + 1]
		local target = if a.bridge then bridges else preview
		target:AddLines({ a.left, b.left, a.right, b.right, a.left, a.right })
	end
end

refresh = function()
	if current and not current.Parent then
		current = nil
	end
	local road = current
	title.Text = if road then `Editing {road.Name}` else "No road selected"
	if road then
		styleButton.Text = `Style: {road:GetAttribute("Style")}`
		for name, box in boxes do
			local value = road:GetAttribute(name)
			if value == nil then -- a road made by an older version
				for _, info in Road.Numbers do
					if info.name == name then
						value = info.default
					end
				end
			end
			box.Text = tostring(value)
		end
		for _, flag in flags do
			flag.button.Text = if road:GetAttribute(flag.name) then flag.on else flag.off
		end
	else
		styleButton.Text = "Style"
		for _, flag in flags do
			flag.button.Text = flag.name
		end
	end
	local marker = selectedWaypoint()
	pointWidth.Text = tostring(marker and marker:GetAttribute("Width") or 0)
	dirty = true
end

--------------------------------------------------------------------------------------------- placing

local mouseConnection: RBXScriptConnection? = nil

local function place()
	local road = current
	if not road then
		return
	end
	local mouse = plugin:GetMouse()
	local ray = mouse.UnitRay
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { Road.folder(false) }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 5000, params)
	if not hit then
		say("Click on the ground.")
		return
	end
	-- build zones are tall invisible boxes: drop straight through to the floor
	local position = hit.Position
	if hit.Instance:IsA("BasePart") and not hit.Instance:IsA("Terrain") and hit.Instance.Transparency > 0.9 then
		local below = Ground.cast(Road.folder(false), position.X, position.Z, false)
		position = if below then below.Position else position
	end
	-- clicking the middle of the road being edited starts a branch off it
	local markers = Road.waypoints(road)
	local last = markers[#markers]
	local _, onSelf = Road.roadAt(position)
	local host = onSelf and Road.roadAt(position)
	if host == road and last and (last.Position - position).Magnitude > (road:GetAttribute("Width") or 24) then
		record("Start branch", function()
			local branch = Road.new()
			for _, name in { "Style", "Width", "Lift", "Cut", "Sculpt", "Rails" } do
				local value = road:GetAttribute(name)
				if value ~= nil then
					branch:SetAttribute(name, value)
				end
			end
			Road.addWaypoint(branch, onSelf :: Vector3)
			current = branch
			Selection:Set({ branch })
			say(`Junction: {branch.Name} starts on {road.Name}. Keep clicking, then build.`)
		end)
		return
	end
	local joined, centre = Road.roadAt(position, road)
	record("Add waypoint", function()
		Road.addWaypoint(road, centre or position)
		say(if joined then `Junction with {joined.Name}.` else `{#Road.waypoints(road)} waypoints. Stop adding to move them.`)
	end)
end

setAdding = function(value: boolean)
	if value and not current then
		say("Press New road first.")
		value = false
	end
	adding = value
	addButton.Text = if adding then "Stop adding waypoints" else "Add waypoints"
	if mouseConnection then
		mouseConnection:Disconnect()
		mouseConnection = nil
	end
	if adding then
		plugin:Activate(true)
		mouseConnection = plugin:GetMouse().Button1Down:Connect(place)
		say("Click the ground to drop waypoints.")
	else
		plugin:Deactivate()
	end
end

plugin.Deactivation:Connect(function()
	if adding then
		setAdding(false)
	end
end)

----------------------------------------------------------------------------------------------- wiring

local function pick()
	local road = Road.of(Selection:Get()[1])
	if road then
		current = road
	end
	refresh()
end

-- everything the preview depends on, so that drags, deletes and undo are all noticed
local function signature(): string
	local road = current
	if not road or not road.Parent then
		return ""
	end
	local parts = { road.Name }
	for name, value in road:GetAttributes() do
		table.insert(parts, `{name}={value}`)
	end
	for _, marker in Road.waypoints(road) do
		table.insert(parts, `{marker.Position}{marker:GetAttribute("Order")}{marker:GetAttribute("Fixed")}{marker:GetAttribute("Width")}`)
	end
	return table.concat(parts, ";")
end

local function open()
	toggle:SetActive(true)
	Road.showMarkers(true)
	table.insert(connections, Selection.SelectionChanged:Connect(pick))
	table.insert(connections, ChangeHistoryService.OnUndo:Connect(refresh))
	table.insert(connections, ChangeHistoryService.OnRedo:Connect(refresh))
	local waited, drawn = 0, ""
	table.insert(connections, RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if busy or waited < 0.15 then
			return
		end
		waited = 0
		local now = signature()
		if dirty or now ~= drawn then
			dirty, drawn = false, now
			draw()
		end
	end))
	pick()
end

local function close()
	toggle:SetActive(false)
	setAdding(false)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	preview:Clear()
	bridges:Clear()
	Road.showMarkers(false)
end

toggle.Click:Connect(function()
	widget.Enabled = not widget.Enabled
end)
widget:GetPropertyChangedSignal("Enabled"):Connect(function()
	if widget.Enabled then
		open()
	else
		close()
	end
end)
plugin.Unloading:Connect(function()
	close()
	preview:Destroy()
	bridges:Destroy()
end)

if widget.Enabled then
	open()
end
