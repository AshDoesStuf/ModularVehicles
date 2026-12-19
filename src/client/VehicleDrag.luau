--[[
	VehicleDrag
	The Move tool's mouse handling: point at the vehicle and it is outlined (selected), hold the left
	button on it to grab it, and drag it along the ground. The scroll wheel raises / lowers it while
	you hold it (the R / T keys and Q / E rotation keep working too).

	It only decides WHERE the vehicle should go and tells the server (TransformVehicle "to" / "lift");
	the server moves it, so the vehicle stays anchored and authoritative.

	  VehicleDrag.update(vehicle, aimVehicle, aimGround)   -- every frame while the Move tool is active
	  VehicleDrag.begin(vehicle, groundPoint)               -- left button went down on the vehicle
	  VehicleDrag.endDrag()                                 -- left button released
	  VehicleDrag.clear()                                   -- tool or build mode left: drop the outline
]]

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local VehicleDrag = {}

local ACTION = "VehicleDragWheel"
local HOVER_COLOR = Color3.fromRGB(235, 240, 250)
local GRAB_COLOR = Color3.fromRGB(70, 130, 220)

local highlight: Highlight?
local dragging = false
local offset = Vector3.zero -- from the point you grabbed to the vehicle's centre, flat on the ground
local pendingLift = 0 -- studs of scroll since the last send
local lastSent = 0
local lastTarget: Vector3? = nil

local function getHighlight(): Highlight
	if not highlight or not highlight.Parent then
		local folder = workspace:FindFirstChild("VehicleSelection")
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "VehicleSelection"
			folder.Parent = workspace
		end
		highlight = Instance.new("Highlight")
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.OutlineTransparency = 0
		highlight.FillColor = GRAB_COLOR
		highlight.Parent = folder
	end
	return highlight :: Highlight
end

local function show(vehicle: Model, grabbing: boolean)
	local outline = getHighlight()
	outline.Adornee = vehicle
	outline.Enabled = true
	outline.OutlineColor = if grabbing then GRAB_COLOR else HOVER_COLOR
	outline.FillTransparency = if grabbing then 0.75 else 1
end

local function hide()
	if highlight then
		highlight.Enabled = false
		highlight.Adornee = nil
	end
end

function VehicleDrag.isDragging(): boolean
	return dragging
end

function VehicleDrag.begin(vehicle: Model, ground: Vector3)
	local body = vehicle.PrimaryPart
	if not body or dragging then
		return
	end
	offset = Vector3.new(body.Position.X - ground.X, 0, body.Position.Z - ground.Z)
	dragging = true
	pendingLift = 0
	lastTarget = nil
	lastSent = 0

	-- the wheel would otherwise zoom the camera while the vehicle is held
	ContextActionService:BindActionAtPriority(ACTION, function(_, _, input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			pendingLift = math.clamp(pendingLift + input.Position.Z * Config.Move.WheelStep, -Config.Move.MaxLift, Config.Move.MaxLift)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.UserInputType.MouseWheel)
end

function VehicleDrag.endDrag()
	if not dragging then
		return
	end
	dragging = false
	ContextActionService:UnbindAction(ACTION)
	if pendingLift ~= 0 then
		Remotes.TransformVehicle:FireServer("lift", pendingLift)
		pendingLift = 0
	end
end

function VehicleDrag.clear()
	VehicleDrag.endDrag()
	hide()
end

-- aimVehicle(vehicle) -> RaycastResult? (the vehicle under the cursor); aimGround(vehicle) -> the ground under it
function VehicleDrag.update(vehicle: Model, aimVehicle, aimGround)
	if not dragging then
		if aimVehicle(vehicle) then
			show(vehicle, false)
		else
			hide()
		end
		return
	end

	show(vehicle, true)
	local now = os.clock()
	if now - lastSent < Config.Move.DragCooldown then
		return
	end
	local sent = false
	if pendingLift ~= 0 then
		Remotes.TransformVehicle:FireServer("lift", pendingLift)
		pendingLift = 0
		sent = true
	end
	local ground = aimGround(vehicle)
	if ground then
		local target = ground.Position + offset
		if not lastTarget or (target - lastTarget).Magnitude > 0.05 then
			Remotes.TransformVehicle:FireServer("to", target)
			lastTarget = target
			sent = true
		end
	end
	if sent then
		lastSent = now
	end
end

return VehicleDrag
