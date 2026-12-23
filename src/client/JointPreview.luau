--[[
	JointPreview
	Shows which way round a module is: the moving head of a joint (for ghosts) and the path it moves
	along (hinge arc, motor ring, piston / slider line), or the way a passenger seat faces. Drawn with
	handle adornments, so it follows its part around and never affects raycasts or physics.

	  JointPreview.draw(part, itemId, parent, withHead) -> { adornments }   destroy them to remove
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage:WaitForChild("Vehicles").Catalog)

local JointPreview = {}

local PATH_COLOR = Color3.fromRGB(255, 200, 60) -- where it moves
local AXIS_COLOR = Color3.fromRGB(80, 230, 255) -- what it turns about / slides along
local RADIUS = 2 -- studs: size of the arc or ring

function JointPreview.draw(part: BasePart, itemId: string, parent: Instance, withHead: boolean): { Instance }
	local list: { Instance } = {}
	local def = Catalog.Items[itemId]
	if not def then
		return list
	end

	local function add(className: string, cframe: CFrame, color: Color3, props: { [string]: any })
		local adornment = Instance.new(className) :: any
		adornment.Adornee = part
		adornment.CFrame = cframe
		adornment.Color3 = color
		adornment.AlwaysOnTop = true
		adornment.ZIndex = 2
		for name, value in props do
			adornment[name] = value
		end
		adornment.Parent = parent
		table.insert(list, adornment)
	end
	local function dot(position: Vector3, color: Color3, radius: number)
		add("SphereHandleAdornment", CFrame.new(position), color, { Radius = radius })
	end
	local function line(from: Vector3, to: Vector3, color: Color3)
		local length = (to - from).Magnitude
		if length > 0.01 then
			-- a cylinder adornment lies along its CFrame's Z axis
			add("CylinderHandleAdornment", CFrame.lookAt((from + to) / 2, to), color, { Height = length, Radius = 0.08 })
		end
	end

	if def.Module == "passenger" or def.Module == "seat" then
		local front = Vector3.new(0, def.Size.Y / 2 + 0.2, -2.5)
		line(Vector3.new(0, front.Y, 0), front, PATH_COLOR)
		dot(front, PATH_COLOR, 0.3)
		return list
	end

	local joint, head = def.Joint, def.Head
	if not joint then
		return list
	end
	local pivot = head.Pivot or head.Offset.Position
	local axis = if joint.Axis == "Y" then Vector3.yAxis else Vector3.xAxis

	if withHead then
		if head.Shape == Enum.PartType.Cylinder then
			add("CylinderHandleAdornment", head.Offset * CFrame.Angles(0, math.pi / 2, 0), head.Color, {
				Height = head.Size.X,
				Radius = head.Size.Y / 2,
				Transparency = 0.35,
				AlwaysOnTop = false,
			})
		else
			add("BoxHandleAdornment", head.Offset, head.Color, {
				Size = head.Size,
				Transparency = 0.35,
				AlwaysOnTop = false,
			})
		end
	end

	local attributes = def.Attributes or {}
	local function value(name: string, default: number): number
		return part:GetAttribute(name) or attributes[name] or default
	end

	if def.Module == "door" then
		if joint.Type == "Hinge" then
			local open = value("OpenAngle", 100)
			local arm = head.Offset.Position - pivot
			arm = Vector3.new(arm.X, 0, arm.Z) * 2
			for i = 0, 12 do
				dot(pivot + CFrame.fromAxisAngle(axis, math.rad(open * i / 12)) * arm, PATH_COLOR, 0.14)
			end
		else
			local to = pivot + axis * value("OpenTravel", 4)
			line(pivot, to, PATH_COLOR)
			dot(to, PATH_COLOR, 0.25)
		end
	elseif joint.Type == "Hinge" then
		line(pivot - axis * 1.6, pivot + axis * 1.6, AXIS_COLOR)
		-- the arc a point sticking out of the head sweeps through (a full ring for a motor)
		local motor = joint.Actuator == "Motor"
		local min = if motor then -180 else value("MinAngle", -90)
		local max = if motor then 180 else value("MaxAngle", 90)
		local out = if joint.Axis == "Y" then Vector3.xAxis else Vector3.yAxis
		for i = 0, 12 do
			local angle = math.rad(min + (max - min) * i / 12)
			dot(pivot + CFrame.fromAxisAngle(axis, angle) * out * RADIUS, PATH_COLOR, 0.14)
		end
		line(pivot, pivot + out * RADIUS, PATH_COLOR) -- where it rests
	else
		local min = value("MinTravel", if joint.Actuator == "Spring" then -value("Stroke", 2) else 0)
		local max = value("MaxTravel", 0)
		line(pivot + axis * min, pivot + axis * max, PATH_COLOR)
		dot(pivot + axis * max, PATH_COLOR, 0.25)
		dot(pivot + axis * min, AXIS_COLOR, 0.25)
	end
	return list
end

return JointPreview
