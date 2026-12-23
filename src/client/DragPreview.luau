--[[
	DragPreview
	One held vehicle: follows the cursor and moves the model on this client only.

	The cursor is read on a flat plane at the height you grabbed, not on whatever is behind the vehicle,
	so the grabbed point stays under the mouse without jumping.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local MovePose = require(Shared.MovePose)

local DragPreview = {}

local MIN_SLOPE = 0.08 -- a view flatter than this would fling the vehicle to the horizon
local GROUND_DEPTH = 200

export type Session = {
	vehicle: Model,
	startPivot: CFrame,
	planeY: number,
	offset: Vector3, -- from the grabbed point to the pivot, flat
	mouse: Vector2,
	moved: boolean,
	groundY: number,
	target: Vector3, -- wanted ground point under the pivot
	forward: Vector3,
	height: number, -- wanted lift
	shownGround: Vector3, -- the same three, smoothed: what is on screen
	shownForward: Vector3,
	shownHeight: number,
	fitForward: Vector3, -- the last pose that fit the build zone
	fitHeight: number,
}

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

-- The floor under a spot. Looks down from just above the current floor, so roofs don't count.
local function floorAt(vehicle: Model, spot: Vector3, floorY: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { vehicle, Players.LocalPlayer.Character }
	params.RespectCanCollide = true
	local origin = Vector3.new(spot.X, floorY + Config.Move.StepUp, spot.Z)
	local hit = workspace:Raycast(origin, Vector3.new(0, -GROUND_DEPTH, 0), params)
	return if hit then hit.Position.Y else floorY
end

function DragPreview.new(vehicle: Model, grab: Vector3): Session
	local pivot = vehicle:GetPivot()
	local lift = vehicle:GetAttribute("Lift") or 0
	local look = flat(pivot.LookVector)
	local forward = if look.Magnitude > 0.05 then look.Unit else Vector3.new(0, 0, -1)

	local box, size = vehicle:GetBoundingBox()
	local floorY = box.Position.Y - size.Y / 2 - lift
	local groundY = floorAt(vehicle, pivot.Position, floorY)
	local ground = Vector3.new(pivot.X, groundY, pivot.Z)

	return {
		vehicle = vehicle,
		startPivot = pivot,
		planeY = grab.Y,
		offset = flat(pivot.Position - grab),
		mouse = UserInputService:GetMouseLocation(),
		moved = false,
		groundY = groundY,
		target = ground,
		forward = forward,
		height = lift,
		shownGround = ground,
		shownForward = forward,
		shownHeight = lift,
		fitForward = forward,
		fitHeight = lift,
	}
end

function DragPreview.rotate(session: Session, degrees: number)
	session.forward = CFrame.Angles(0, math.rad(degrees), 0):VectorToWorldSpace(session.forward)
	session.moved = true
end

function DragPreview.lift(session: Session, studs: number)
	session.height = math.clamp(session.height + studs, 0, Config.Move.MaxLift)
	session.moved = true
end

-- Where the cursor's ray meets the grab plane
local function cursorOnPlane(planeY: number): Vector3?
	local location = UserInputService:GetMouseLocation()
	local ray = workspace.CurrentCamera:ViewportPointToRay(location.X, location.Y)
	if math.abs(ray.Direction.Y) < MIN_SLOPE then
		return nil
	end
	local distance = (planeY - ray.Origin.Y) / ray.Direction.Y
	return if distance > 0 then ray.Origin + ray.Direction * distance else nil
end

local function followCursor(session: Session)
	local mouse = UserInputService:GetMouseLocation()
	if not session.moved and (mouse - session.mouse).Magnitude < Config.Move.DragDeadzone then
		return
	end
	local point = cursorOnPlane(session.planeY)
	local root = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	if not point or not root then
		return
	end
	local spot = point + session.offset
	-- the server refuses anything further than this from your character
	local away = flat(spot - root.Position)
	local reach = Config.Move.MaxDistance * 0.95
	if away.Magnitude > reach then
		spot -= away.Unit * (away.Magnitude - reach)
	end
	session.groundY = floorAt(session.vehicle, spot, session.groundY)
	session.target = Vector3.new(spot.X, session.groundY, spot.Z)
	session.moved = true
end

-- Puts the model at a pose. One that doesn't fit the zone (too high, say) is undone, along with the
-- turn or lift that asked for it, so the next input works from what is on screen.
local function show(session: Session, ground: Vector3, forward: Vector3, height: number)
	local vehicle = session.vehicle
	local before = vehicle:GetPivot()
	if MovePose.apply(vehicle, ground, forward, height) then
		session.fitForward, session.fitHeight = forward, height
	else
		vehicle:PivotTo(before)
		session.forward, session.height = session.fitForward, session.fitHeight
		session.shownForward, session.shownHeight = session.fitForward, session.fitHeight
	end
end

function DragPreview.step(session: Session, deltaTime: number)
	followCursor(session)
	if not session.moved then
		return
	end
	local alpha = 1 - math.exp(-Config.Move.Smoothing * deltaTime)
	session.shownGround = session.shownGround:Lerp(session.target, alpha)
	session.shownForward = CFrame.lookAt(Vector3.zero, session.shownForward)
		:Lerp(CFrame.lookAt(Vector3.zero, session.forward), alpha).LookVector
	session.shownHeight += (session.height - session.shownHeight) * alpha
	show(session, session.shownGround, session.shownForward, session.shownHeight)
end

-- Jumps to the final pose and returns what to send the server; nil if it was only a click
function DragPreview.finish(session: Session)
	if not session.moved then
		return nil
	end
	show(session, session.target, session.forward, session.height)
	-- what is on screen may have been slid back from the zone's edge, so send that
	local shown = session.vehicle:GetPivot().Position
	return {
		vehicle = session.vehicle,
		ground = Vector3.new(shown.X, session.target.Y, shown.Z),
		forward = session.fitForward,
		lift = session.fitHeight,
	}
end

function DragPreview.cancel(session: Session)
	if session.vehicle.Parent then
		session.vehicle:PivotTo(session.startPivot)
	end
end

return DragPreview
