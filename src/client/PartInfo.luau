--[[
	PartInfo
	Part descriptions for the builder: a short tooltip over the palette buttons, and an info box
	(what it does, how to use it, stats) for the part in hand or the one picked in the Properties tab.
	To describe a new part, add it to TEXT. {Name} in a text becomes that key from Config.Keys.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)

local Space = require(script.Parent.Space)

local PartInfo = {}

local BLOCK = { "Plain structure.", "The building piece everything else mounts on.", "Click a face to attach it. {TurnPart} turns it. Edit tab: move, rotate or resize." }
local SLOPE = { "Sloped structure.", "A sloped or rounded piece for shaping the body.", "{TurnPart} cycles the ways round. The Edit tool can move it but not resize it." }
local WHEEL_USE = "Mount on a side face. Set Driven / Steers in the Wheels tab. Needs an engine to drive."
local JOINT_USE = "Build onto its head. Move it while driving with {Joint}. Set its group in the Groups tab, limits and speed in Properties."
local SENSOR_USE = "Fit it, then read it from a program on a Computer."

-- { tooltip, what it does, how to use it }
local TEXT = {
	wheel = { "All-round wheel.", "A wheel with suspension and tyre grip.", WHEEL_USE },
	small_wheel = { "Compact wheel.", "A smaller wheel for light or low builds.", WHEEL_USE },
	offroad_wheel = { "Big, grippy wheel.", "A large wheel with extra grip.", WHEEL_USE },
	slick_wheel = { "Highest grip.", "A racing tyre with the most grip.", WHEEL_USE },
	drift_wheel = { "Slides sideways.", "Low sideways grip, for drifting.", WHEEL_USE },
	engine = { "Powers wheels, tracks and pads.", "Adds drive force and top speed. Several engines add up.", "Fit it anywhere. Drive with W / S." },
	transmission = { "Automatic gearbox.", "Low gears pull harder, high gears run faster. Without one the engine has less force and top speed.", "Fit it anywhere. It shifts by itself." },
	wing = { "Lift for planes.", "Makes lift and drag from airspeed. Stalls if the angle is too steep.", "Fit one on each side (use Mirror). {NoseUp} / {NoseDown} pitch." },
	propeller = { "Thrust for planes and copters.", "Pushes along its axle and weakens with speed.", "Face it forward for a plane or up for a copter. W / S sets a throttle level that stays." },
	jet = { "Strong, fast thrust.", "Keeps pushing at much higher speeds than a propeller.", "Point it along the way you want to go. W / S sets a throttle level that stays." },
	thruster = { "Small rocket on a key.", "Pushes toward the face it is mounted on while its key is held.", "Hold {Thruster}. Pick its key slot in Properties; thrusters on one slot fire together." },
	boat_motor = { "Drives a boat.", "Pushes toward the nose and steers, only while its propeller is under water. Needs no engine.", "Fit it low on the back. W / S drive, A / D turn." },
	rudder = { "Sharper boat turns.", "Turns the boat while under water, more the faster it goes. Stacks.", "Fit it low on the back." },
	float = { "Keeps you afloat.", "A very light pontoon that holds up heavy builds in water.", "Fit them low, on both sides (use Mirror)." },
	spoiler = { "Grip at speed.", "Downforce that grows with speed, with a little extra drag.", "Fit it anywhere on a car." },
	turbo = { "Temporary boost.", "Extra thrust from a tank that drains and recharges. Several stack.", "Hold {Boost} while driving." },
	handbrake = { "Makes the rear slide.", "Wheels that don't steer lock up and lose grip.", "Hold {Handbrake} while driving." },
	spring_soft = { "Softer suspension.", "Longer, softer travel for the whole vehicle. Stacks.", "Fit it anywhere." },
	spring_sport = { "Stiffer suspension.", "Shorter, stiffer travel for the whole vehicle. Stacks.", "Fit it anywhere." },
	strut = { "Sprung mount.", "A head that slides out on its own spring.", "Build a wheel or other part onto the head." },
	servo = { "Sharper steering.", "More steering angle and quicker response. Stacks.", "Fit it anywhere." },
	tilt_limiter = { "Stops you flipping.", "Caps pitch and roll in the air and levels out when you let go. Weightless.", "Needs a propeller, jet or wing." },
	headlight = { "Lights the way.", "Shines out of the face it is mounted on. Weightless.", "{Lights} switches the lights." },
	tail_light = { "Brake light.", "Glows with the lights and brightens when you slow down. Weightless.", "{Lights} switches the lights." },
	underglow = { "Coloured glow.", "Lights up the ground around it. Weightless.", "{Lights} switches the lights." },
	beacon = { "Flashing light.", "Flashes while the lights are on. Weightless.", "{Lights} switches the lights." },
	radio = { "Plays music.", "Everyone nearby can hear it. Pick a track with the Radio button while driving; volume is in Properties.", "= switches it on and off." },
	stabilizer = { "Keeps you level.", "Levels the vehicle and damps spin. Weightless.", "Works while driving. Held pitch, roll or yaw keys override it." },
	hinge = { "Powered swinging joint.", "Swings its head and holds the angle. For flaps, doors and arms.", JOINT_USE },
	turntable = { "Turns left and right.", "Rotates its head and holds the angle.", JOINT_USE },
	motor = { "Continuous spin.", "Spins its head and keeps going when you let go. For rotors and drills.", JOINT_USE },
	pivot = { "Free hinge.", "Swings freely under gravity and pushes.", "Build onto its head. Set limits and friction in Properties." },
	piston = { "Extends and retracts.", "Pushes its head straight out and holds the length.", JOINT_USE },
	screw_piston = { "Piston that spins.", "Turns its head while extending or retracting.", JOINT_USE },
	slider = { "Free slide.", "Its head slides wherever gravity and pushes send it.", "Build onto its head. {TurnPart} turns the slide direction." },
	door = { "Swinging door.", "Anyone can open it unless it is set to owner only. Stays as you leave it.", "Walk up and press E. {TurnPart} turns it. Set the angle in Properties." },
	sliding_door = { "Sliding door.", "Slides sideways to open. Stays as you leave it.", "Walk up and press E. {TurnPart} turns it. Set the distance in Properties." },
	truss = { "Open lattice beam.", "Much lighter than a solid block, but weaker. You can climb it.", "{TurnPart} stands it up. The Edit tool changes its length." },
	driver_seat = { "Where you drive.", "The owner's seat. One per vehicle.", "Press {Enter} to get in." },
	passenger_seat = { "Seat for others.", "Any player can ride. It can also be a co-op seat.", "{TurnPart} sets the way it faces. Choose controls, weapons and cameras in Properties." },
	rc_receiver = { "Remote control.", "Lets you drive without sitting in the vehicle. Weightless.", "Press {Remote} within range." },
	camera = { "Extra view.", "Looks out of the face it is mounted on. Weightless.", "Press {Camera} while driving, or in a seat with camera access." },
	hitch = { "Tows a trailer.", "Couples two of your vehicles by rope or rigid bar.", "Fit one on each vehicle, then press {Hitch} while driving." },
	loader = { "Carries a saved vehicle.", "Brings out the blueprint picked in Properties and holds it until released. One per vehicle.", "Press {Loader} while driving." },
	load_point = { "Makes a vehicle loadable.", "A blueprint needs one before a Loader can take it. This face meets the Loader. Weightless.", "Fit it, then save the blueprint." },
	ball_hitch = { "Ball and socket hitch.", "Pulls a trailer onto the ball, where it swivels.", "Fit a hitch on each vehicle, stop, then press {Hitch}." },
	control_hitch = { "Hitch with controls.", "A ball hitch that also works the towed joints, weapons and Loader.", "Put it on the tow vehicle. Press {SwitchControl} to switch." },
	ram = { "Pushes on a Ram Mount.", "Lifts whatever its mount is on. Put that part on a Pivot.", "Give ram and mount the same Link number in Properties." },
	ram_link = { "Ram and mount in two clicks.", "Lifts whatever the second end is on. Put that part on a Pivot.", "Click the base, then the part to push." },
	rope = { "Rope between two points.", "Only pulls, when tight. Useful between parts that move on joints.", "Click one end, then the other. Slack is in Properties." },
	brace = { "Beam between two points.", "Rigid, at any angle. Can't cross a joint.", "Click one end, then the other." },
	ram_mount = { "Where a ram pushes.", "Fit it to the underside of the part to be lifted.", "Set its Link to match the Hydraulic Ram." },
	track = { "Tank track.", "Sprung track that can turn on the spot. Don't mix with wheels.", "Needs an engine. A / D turn." },
	hoverpad = { "Floats above ground.", "Hovers over ground or water with very little grip. Don't mix with wheels or tracks.", "Needs an engine to move. A / D turn." },
	bolt = { "Releases parts.", "Drops everything held on only through this bolt.", "Press {Release} while driving. Pick the key in Properties." },
	booster = { "Propels a released chunk.", "Fires briefly once released, pushing toward the face it is mounted on.", "Put it at the back of anything held by a Release Bolt." },
	warhead = { "Explodes on impact.", "Arms after release and explodes when the chunk hits something.", "Build it onto a chunk held by a Release Bolt." },
	seeker = { "Homes in on vehicles.", "Steers a released chunk at the nearest vehicle you are allowed to hit.", "Put it on the nose, with a Booster and a Warhead, behind a Release Bolt set to debris." },
	respawner = { "Replaces lost parts.", "Rebuilds what was held through it after it is fired or destroyed.", "Put it between the vehicle and the parts, e.g. under a missile." },
	cannon = { "Fires shells.", "Shoots explosive shells, then reloads.", "Hold {Fire} while driving or in a gunner seat." },
	spike = { "Stabs what you ram.", "Hurts vehicles you drive into. Faster hits do more damage.", "Mount it facing the way you charge." },
	saw = { "Spinning blade.", "Cuts vehicles and destructibles it touches.", "Set Activation and the fire key in Properties." },
	flamethrower = { "Short range fire.", "Burns what is just in front of it.", "Set Activation and the fire key in Properties." },
	computer = { "Runs your programs.", "Controls the vehicle with code while it is driven. Weightless.", "Properties tab: Edit program." },
	altimeter = { "Reads height.", "Gives altitude, vertical speed and height above ground. Weightless.", SENSOR_USE },
	speed_sensor = { "Reads speed.", "Gives total, forward and side speed. Weightless.", SENSOR_USE },
	gyro_sensor = { "Reads tilt.", "Gives pitch, roll and turn rates. Weightless.", SENSOR_USE },
	gps = { "Reads position.", "Gives position and heading. Weightless.", SENSOR_USE },
	range_finder = { "Reads distance.", "Measures what is straight out of its face. Weightless.", SENSOR_USE },
	radar = { "Finds vehicles.", "Gives distance and direction to the nearest other vehicle. Weightless.", SENSOR_USE },
}

-- { attribute, label, unit }, in the order shown
local STATS = {
	{ "Thrust", "Thrust" }, { "TopSpeed", "Top speed" }, { "MaxSpeed", "Max speed" }, { "Gears", "Gears" },
	{ "LowRatio", "Low ratio" }, { "HighRatio", "High ratio" }, { "Radius", "Radius", " studs" },
	{ "Grip", "Grip" }, { "SideGrip", "Side grip" }, { "Area", "Area" }, { "CL", "Lift coefficient" },
	{ "Power", "Boost power" }, { "Duration", "Boost time", " s" }, { "Recharge", "Recharge", " s" },
	{ "HoverHeight", "Hover height", " studs" }, { "TravelBonus", "Travel change" }, { "DampingBonus", "Damping change" },
	{ "AngleBonus", "Angle bonus" }, { "ResponseBonus", "Response bonus" }, { "Strength", "Strength" },
	{ "Damping", "Damping" }, { "MinAngle", "Min angle", "°" }, { "MaxAngle", "Max angle", "°" },
	{ "MinTravel", "Min travel", " studs" }, { "MaxTravel", "Max travel", " studs" }, { "Speed", "Joint speed" },
	{ "Accel", "Acceleration" }, { "SpinPerStud", "Spin per stud", "°" }, { "Friction", "Friction" },
	{ "Stroke", "Travel", " studs" }, { "Sag", "Ride sag" }, { "DampingRatio", "Damping ratio" },
	{ "Range", "Range", " studs" }, { "MaxRange", "Max range", " studs" }, { "FieldOfView", "Field of view", "°" },
	{ "Slack", "Rope slack", " studs" }, { "Turning", "Turning" },
}

local tooltip: TextLabel, box: Frame, label: TextLabel
local openId: string? = nil -- what the info box was opened for (nil = closed)
local openPart: Instance? = nil -- the placed part, or nil for a palette button

local function keyName(key: Enum.KeyCode): string
	local name = UserInputService:GetStringForKeyCode(key)
	return if name:match("%S") then name:upper() else key.Name
end

local function fill(text: string, attribute: (string) -> any): string
	return (text:gsub("{(%a+)}", function(token)
		local key: any = (Config.Keys :: any)[token]
		if token == "Joint" then
			key = Config.Keys.Hinge[attribute("Channel") or 1]
		elseif token == "Thruster" then
			key = Config.Thruster.Keys[attribute("Control") or 1]
		elseif token == "Release" then
			key = Config.Keys.Release[attribute("Control") or 1]
		elseif token == "Fire" then
			key = Config.Keys.Fire[attribute("FireKey") or 1]
		end
		if typeof(key) == "table" then
			local names = {}
			for _, one in key do
				table.insert(names, keyName(one))
			end
			return table.concat(names, " / ")
		end
		return if key then keyName(key) else token
	end))
end

local function textFor(itemId: string): { string }?
	local def = Catalog.Items[itemId]
	if not def then
		return nil
	end
	return TEXT[itemId] or (if def.Module == "shape" then SLOPE elseif def.Module == "block" then BLOCK else nil)
end

local function hideTooltip()
	if tooltip then
		tooltip.Visible = false
	end
end
PartInfo.hideTooltip = hideTooltip

local function makeLabel(parent: Instance): TextLabel
	local made = Instance.new("TextLabel")
	made.BackgroundTransparency = 1
	made.Font = Enum.Font.Gotham
	made.TextSize = 13
	made.TextColor3 = Color3.fromRGB(220, 224, 232)
	made.TextWrapped = true
	made.RichText = true
	made.TextXAlignment = Enum.TextXAlignment.Left
	made.AutomaticSize = Enum.AutomaticSize.Y
	made.Parent = parent
	return made
end

local function pad(object: GuiObject)
	Instance.new("UICorner", object).CornerRadius = UDim.new(0, 8)
	local padding = Instance.new("UIPadding", object)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
end

local function init()
	if box then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "PartInfo"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	box = Instance.new("Frame")
	box.Position = UDim2.new(0, 12, 0, 12) -- update() moves it past whatever is there
	box.Size = UDim2.fromOffset(270, 0)
	box.AutomaticSize = Enum.AutomaticSize.Y
	box.BackgroundColor3 = Color3.fromRGB(24, 26, 33)
	box.BackgroundTransparency = 0.1
	box.BorderSizePixel = 0
	box.Active = true -- clicks must not fall through and place a part
	box.Visible = false
	box.Parent = gui
	pad(box)
	label = makeLabel(box)
	label.Size = UDim2.new(1, 0, 0, 0)

	tooltip = makeLabel(gui)
	tooltip.Size = UDim2.fromOffset(200, 0)
	tooltip.BackgroundColor3 = Color3.fromRGB(12, 13, 18)
	tooltip.BackgroundTransparency = 0
	tooltip.ZIndex = 10
	tooltip.Visible = false
	pad(tooltip)
end

PartInfo.hideTooltip = hideTooltip

function PartInfo.bind(button: GuiButton, itemId: string)
	init()
	button.MouseEnter:Connect(function()
		local text = textFor(itemId)
		if text then
			tooltip.Text = text[1]
			local corner = button.AbsolutePosition
			tooltip.Position = UDim2.fromOffset(corner.X + button.AbsoluteSize.X + 8, corner.Y)
			tooltip.Visible = true
		end
	end)
	button.MouseLeave:Connect(hideTooltip)
	button.MouseButton2Click:Connect(function()
		hideTooltip()
		PartInfo.toggle(itemId)
	end)
end

-- Opens the box for a palette item or a placed part; the same one again closes it
function PartInfo.toggle(itemId: string?, part: Instance?)
	if itemId == openId and part == openPart then
		openId, openPart = nil, nil
	else
		openId, openPart = itemId, part
	end
end

function PartInfo.close()
	openId, openPart = nil, nil
end

-- Call every frame: draws the open box (a placed part shows its own settings) or hides it
function PartInfo.update()
	init()
	if openPart and not openPart:IsDescendantOf(workspace) then
		PartInfo.close() -- the part was removed
	end
	local itemId, part = openId, openPart
	local text = if itemId then textFor(itemId) else nil
	if not itemId or not text then
		box.Visible = false
		return
	end
	local def = Catalog.Items[itemId]
	local function attribute(name: string): any
		local own = if part then part:GetAttribute(name) else nil
		if own ~= nil then
			return own
		end
		return def.Attributes and def.Attributes[name]
	end

	local size = if part and part:IsA("BasePart") then part.Size else def.Size
	local function number(value: number): string
		return tostring(math.round(value * 100) / 100)
	end
	local stats = { `Size: {number(size.X)} × {number(size.Y)} × {number(size.Z)} studs` }
	for _, stat in STATS do
		local value = attribute(stat[1])
		if typeof(value) == "number" then
			table.insert(stats, `{stat[2]}: {math.round(value * 100) / 100}{stat[3] or ""}`)
		end
	end

	-- the same text again costs nothing: Roblox ignores a property set to its current value
	label.Text = `<b>{def.Name}</b>\n{text[2]}\n\n<b>How to use</b>\n{fill(text[3], attribute)}\n\n<b>Stats</b>\n{table.concat(stats, "\n")}`
	box.Visible = true
	-- top left, beside any panel there (the build palette)
	local screen = box.Parent :: ScreenGui
	local at, boxSize = screen.AbsolutePosition, box.AbsoluteSize
	local x = Space.past(Space.panels(screen), at.X + 12, at.Y + 12, at.Y + 12 + boxSize.Y, boxSize.X, 10) - at.X
	box.Position = UDim2.fromOffset(x, 12)
end

return PartInfo
