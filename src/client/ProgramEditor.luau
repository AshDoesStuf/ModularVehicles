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

local ProgramEditor = {}

local HELP = [[
READINGS (need the sensor)
Altimeter: altitude vspeed height
Speed Sensor: speed forward_speed side_speed
Gyro Sensor: pitch roll pitch_rate roll_rate yaw_rate
GPS: x z heading
Radar: target bearing rise
Range Finder: range(port)
Always: time dt mass
  key_throttle key_steer key_elevator key_rudder

CONTROLS (set them)
throttle steer elevator rudder  (-1 to 1)
lift  (0 to 1, rotor throttle)
brake boost  (true / false)
group(n, -1 to 1)   thruster(slot, on)
fire(key)   release(slot)

OUTPUT
show("label", value)   print(a, b)

LANGUAGE
x = 1          -- kept between frames
if a then ... elseif b then ... else ... end
while a do ... end
and or not == ~= < <= > >= .. + - * / % ^
abs min max clamp floor ceil round sqrt sign
lerp wrap sin cos tan asin acos atan2 (degrees)

EXAMPLE: hold altitude 50
lift = clamp(0.5 + (50 - altitude) * 0.02 - vspeed * 0.05, 0, 1)
]]

local BACK = Color3.fromRGB(24, 26, 33)
local FIELD = Color3.fromRGB(32, 35, 44)
local NORMAL = Color3.fromRGB(48, 52, 64)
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

local function code(item: TextLabel | TextBox)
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
	box.PlaceholderText = "-- write your program here"
	box.Text = ""
	box.Parent = editor
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if current then
			drafts[current] = box.Text
		end
		check()
	end)

	local help = Instance.new("TextLabel")
	code(help)
	help.TextSize = 12
	help.Text = HELP
	help.Parent = scroller(frame, UDim2.new(0.6, 5, 0, 10), UDim2.new(0.4, -15, 1, -84))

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
