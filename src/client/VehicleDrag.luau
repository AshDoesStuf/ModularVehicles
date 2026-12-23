--[[
	VehicleDrag
	The Move tool's mouse handling: point at the vehicle and it is outlined (selected), hold the left
	button on it to grab it, and drag it along the ground. The scroll wheel or R / T raise and lower it,
	Q / E rotate it.

	While it is held only this client moves it, every frame, so there is no network delay. Letting go
	sends the server the final spot; the server places it and answers with where it really ended up.

	  VehicleDrag.init()
	  VehicleDrag.update(vehicle, aimVehicle)   -- every frame while the Move tool is active
	  VehicleDrag.begin(vehicle, grabPoint)     -- left button went down on the vehicle
	  VehicleDrag.rotate(degrees) / .lift(studs) -- while held
	  VehicleDrag.endDrag()                     -- left button released: keep the new spot
	  VehicleDrag.clear()                       -- tool or build mode left
]]

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local DragPreview = require(script.Parent.DragPreview)
local SelectionOutline = require(script.Parent.SelectionOutline)

local VehicleDrag = {}

local ACTION = "VehicleDragWheel"

local session: DragPreview.Session? = nil

function VehicleDrag.isDragging(): boolean
	return session ~= nil
end

function VehicleDrag.rotate(degrees: number)
	if session then
		DragPreview.rotate(session, degrees)
	end
end

function VehicleDrag.lift(studs: number)
	if session then
		DragPreview.lift(session, studs)
	end
end

function VehicleDrag.begin(vehicle: Model, grab: Vector3)
	if session or not vehicle.PrimaryPart then
		return
	end
	session = DragPreview.new(vehicle, grab)

	-- the wheel would otherwise zoom the camera while the vehicle is held
	ContextActionService:BindActionAtPriority(ACTION, function(_, _, input)
		VehicleDrag.lift(input.Position.Z * Config.Move.WheelStep)
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.UserInputType.MouseWheel)
end

local function release(): DragPreview.Session?
	local released = session
	if released then
		session = nil
		ContextActionService:UnbindAction(ACTION)
	end
	return released
end

function VehicleDrag.endDrag()
	local released = release()
	if not released or not released.vehicle.Parent then
		return
	end
	local placement = DragPreview.finish(released)
	if placement then
		Remotes.TransformVehicle:FireServer("place", placement)
	end
end

function VehicleDrag.clear()
	local held = session
	if held then
		if held.vehicle.Parent and held.vehicle:GetAttribute("Building") then
			VehicleDrag.endDrag()
		else
			-- the server won't accept a move any more: undo the preview
			release()
			DragPreview.cancel(held)
		end
	end
	SelectionOutline.hide()
end

-- aimVehicle(vehicle) -> RaycastResult? (the vehicle under the cursor)
function VehicleDrag.update(vehicle: Model, aimVehicle, deltaTime: number)
	if session and session.vehicle ~= vehicle then
		VehicleDrag.clear()
	end
	if session then
		SelectionOutline.show(vehicle, true)
		DragPreview.step(session, deltaTime)
	elseif aimVehicle(vehicle) then
		SelectionOutline.show(vehicle, false)
	else
		SelectionOutline.hide()
	end
end

function VehicleDrag.init()
	Remotes.TransformResult.OnClientEvent:Connect(function(vehicle: Model?, pivot: CFrame)
		-- not if it has been grabbed again, or has left build mode, in the meantime
		if vehicle and vehicle.Parent and vehicle:GetAttribute("Building") and not (session and session.vehicle == vehicle) then
			vehicle:PivotTo(pivot)
		end
	end)
end

return VehicleDrag
