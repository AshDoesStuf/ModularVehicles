--[[
	CameraView
	Looking through the vehicle's Camera modules while you drive it (from the seat or by remote
	control), or while you sit in a Passenger Seat that may use them. The normal view is view 0; Config.Keys.Camera steps through the cameras (sorted by part
	Uid, so the order is stable) and back to the normal view.

	A camera looks out of the face it is mounted on (its local +Y), with the vehicle's up as "up".
	DriveController (source "drive") and CrewOperator (source "crew") call update() every frame with
	the cameras they scanned, cycle() on the key, and reset() when they stop. Whoever called update()
	last holds the view, and only their reset() gives it back: DriveController resets every frame
	while you aren't driving, which must not end a passenger's view.
]]

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local crosshair: ScreenGui? = nil

local CameraView = {}

local BIND_NAME = "VehicleCameraView"
local DEFAULT_FOV = 70
local LENS_GAP = 0.4 -- studs in front of the camera's face, so the camera part itself isn't in view

local cameras: { BasePart } = {}
local vehicleModel: Model? = nil
local index = 0 -- 0 = the normal view, else the camera being looked through
local saved: { type: Enum.CameraType, fov: number }? = nil
local bound = false
local holder: string? = nil -- the source that last called update()

local function lensCFrame(part: BasePart, body: BasePart?): CFrame
	local look = part.CFrame.UpVector
	local position = part.Position + look * (part.Size.Y / 2 + LENS_GAP)
	local up = if body then body.CFrame.UpVector else Vector3.yAxis
	if math.abs(look:Dot(up)) > 0.98 then
		up = if body then body.CFrame.LookVector else Vector3.zAxis
	end
	return CFrame.lookAt(position, position + look, up)
end

local function render()
	local camera = workspace.CurrentCamera
	local part = cameras[index]
	if not camera or not part or not part.Parent then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = lensCFrame(part, if vehicleModel then vehicleModel.PrimaryPart else nil)
	local fov = part:GetAttribute("FieldOfView")
	camera.FieldOfView = if typeof(fov) == "number" then math.clamp(fov, 20, 120) else DEFAULT_FOV
end

local function showCrosshair(visible: boolean)
	if not crosshair then
		local gui = Instance.new("ScreenGui")
		gui.Name = "CameraCrosshair"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true -- so the middle of the gui is the middle of the camera's view
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		for _, size in { Vector2.new(18, 2), Vector2.new(2, 18) } do
			local line = Instance.new("Frame")
			line.AnchorPoint = Vector2.new(0.5, 0.5)
			line.Position = UDim2.fromScale(0.5, 0.5)
			line.Size = UDim2.fromOffset(size.X, size.Y)
			line.BackgroundColor3 = Color3.new(1, 1, 1)
			line.BorderSizePixel = 0
			line.Parent = gui
			local stroke = Instance.new("UIStroke", line) -- dark edge, visible against the sky
			stroke.Transparency = 0.5
		end
		crosshair = gui
	end
	(crosshair :: ScreenGui).Enabled = visible
end

local function leaveCameras()
	index = 0
	showCrosshair(false)
	if bound then
		bound = false
		RunService:UnbindFromRenderStep(BIND_NAME)
	end
	local camera = workspace.CurrentCamera
	if saved and camera then
		camera.CameraType = saved.type
		camera.FieldOfView = saved.fov
	end
	saved = nil
end

local function enter(newIndex: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if newIndex == 0 then
		leaveCameras()
		return
	end
	if not saved then
		saved = { type = camera.CameraType, fov = camera.FieldOfView }
	end
	index = newIndex
	showCrosshair(true)
	if not bound then
		bound = true
		RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 1, render)
	end
end

local function byUid(a: BasePart, b: BasePart): boolean
	return (a:GetAttribute("Uid") or 0) < (b:GetAttribute("Uid") or 0)
end

-- Called every frame with the vehicle being ridden and its scanned camera parts
function CameraView.update(source: string, vehicle: Model, parts: { BasePart })
	if holder ~= source then
		leaveCameras()
		holder = source
	end
	vehicleModel = vehicle
	cameras = table.clone(parts)
	table.sort(cameras, byUid)
	-- a camera that was removed while looking through it: back to the normal view
	if index > #cameras then
		leaveCameras()
	end
end

-- Next camera, then the normal view, then the first camera again
function CameraView.cycle()
	if #cameras == 0 then
		return
	end
	enter((index + 1) % (#cameras + 1))
end

-- `source` has stopped driving or riding: give the camera back, unless somebody else holds it
function CameraView.reset(source: string)
	if holder ~= source then
		return
	end
	holder = nil
	cameras = {}
	vehicleModel = nil
	leaveCameras()
end

-- For the hint: nil when there is nothing to cycle through
function CameraView.label(): string?
	if #cameras == 0 then
		return nil
	end
	if index == 0 then
		return "Camera view"
	end
	return `Camera {index}/{#cameras}`
end

return CameraView
