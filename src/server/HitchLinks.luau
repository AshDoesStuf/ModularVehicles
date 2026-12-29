--[[
	HitchLinks
	The two ways to join a pair of hitches (see Hitches for when and why). Each builder takes the hitch that
	tows and the hitch that is towed, and returns
	  link            the instance that IS the coupling, named "Drawbar": destroying it ends the coupling
	  towAttachment   the attachment on the towed hitch (Hitches watches it too)
	Both are parented to the tow hitch, and everything else they make hangs off one of those two or off the
	hitch ("RopeEnd"), so Hitches can tear a coupling down without knowing which kind it was.

	rope   A RopeConstraint between the two hitch balls. It only ever PULLS, and only once it is tight, so it
	       adds no stiffness and no lever arm: a copter can tilt to hover with a car dangling underneath, and
	       a trailer can roll up beside you and drop back. Its length is how far apart the balls are when it
	       is coupled, plus some slack, so the two hitches don't have to be lined up first.
	bar    A rigid drawbar welded to the tow hitch, ending in a ball joint at the trailer's hitch with a swing
	       and a twist limit. For trailers that should follow a car like a real one: it carries load and
	       pushes as well as pulls, but it is stiff, and it is a lever: whatever you tow is felt by the
	       vehicle's own tilt.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local HitchLinks = {}

local BAR_COLOR = Color3.fromRGB(70, 74, 86)
local ROPE_COLOR = BrickColor.new("Dark stone grey")

-- The middle of a hitch's ball, in world space
function HitchLinks.tipOf(hitch: BasePart): Vector3
	return hitch.CFrame:PointToWorldSpace(Vector3.new(0, Config.Hitch.TipOffset, 0))
end

-- Does this tow hitch tie a rope (the default) or fit a rigid bar?
function HitchLinks.isRope(hitch: BasePart): boolean
	return hitch:GetAttribute("Rope") ~= false
end

-- Ball and Control Hitches join ball to ball, after moving the trailer (see Hitches)
function HitchLinks.isBall(hitch: BasePart): boolean
	return hitch:GetAttribute("Ball") == true
end

function HitchLinks.range(hitch: BasePart): number
	if HitchLinks.isBall(hitch) then
		return Config.Hitch.SnapRange
	end
	return if HitchLinks.isRope(hitch) then Config.Hitch.RopeRange else Config.Hitch.Range
end

function HitchLinks.rope(towerHitch: BasePart, towedHitch: BasePart): (Instance, Attachment)
	local settings = Config.Hitch
	local tip = Vector3.new(0, settings.TipOffset, 0)

	local ropeEnd = Instance.new("Attachment")
	ropeEnd.Name = "RopeEnd"
	ropeEnd.Position = tip
	ropeEnd.Parent = towerHitch

	local towAttachment = Instance.new("Attachment")
	towAttachment.Name = "TowAttachment"
	towAttachment.Position = tip
	towAttachment.Parent = towedHitch

	local slack = towerHitch:GetAttribute("Slack") or settings.RopeSlack
	local distance = (ropeEnd.WorldPosition - towAttachment.WorldPosition).Magnitude

	local rope = Instance.new("RopeConstraint")
	rope.Name = "Drawbar"
	rope.Attachment0 = ropeEnd
	rope.Attachment1 = towAttachment
	rope.Length = math.max(distance, 0.5) + slack
	rope.Restitution = 0 -- a snatch doesn't bounce the trailer back
	rope.WinchEnabled = false
	rope.Visible = true
	rope.Thickness = settings.RopeThickness
	rope.Color = ROPE_COLOR
	rope.Parent = towerHitch
	return rope, towAttachment
end

-- Call once the two balls are in the same place
function HitchLinks.ball(towerHitch: BasePart, towedHitch: BasePart): (Instance, Attachment)
	local settings = Config.Hitch
	local tip = HitchLinks.tipOf(towerHitch)
	local axis = towerHitch.CFrame.UpVector
	local up = if math.abs(axis.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	-- X along the tow hitch's neck (the swing limit is measured from it); both sides start identical
	local frame = CFrame.lookAt(tip, tip + axis, up) * CFrame.Angles(0, math.pi / 2, 0)

	local towerEnd = Instance.new("Attachment")
	towerEnd.Name = "RopeEnd" -- the name Hitches cleans up
	towerEnd.Parent = towerHitch
	towerEnd.WorldCFrame = frame

	local towAttachment = Instance.new("Attachment")
	towAttachment.Name = "TowAttachment"
	towAttachment.Parent = towedHitch
	towAttachment.WorldCFrame = frame

	local socket = Instance.new("BallSocketConstraint")
	socket.Name = "Drawbar"
	socket.Attachment0 = towerEnd
	socket.Attachment1 = towAttachment
	socket.LimitsEnabled = true
	socket.UpperAngle = settings.SwingAngle
	socket.TwistLimitsEnabled = true
	socket.TwistLowerAngle = -settings.TwistLimit
	socket.TwistUpperAngle = settings.TwistLimit
	socket.MaxFrictionTorque = settings.Friction
	socket.Restitution = 0
	socket.Parent = towerHitch
	return socket, towAttachment
end

function HitchLinks.bar(towerHitch: BasePart, towedHitch: BasePart): (Instance, Attachment)
	local settings = Config.Hitch
	local towerTip, towedTip = HitchLinks.tipOf(towerHitch), HitchLinks.tipOf(towedHitch)
	local offset = towedTip - towerTip
	local length = offset.Magnitude
	local direction = if length > 1e-3 then offset / length else towerHitch.CFrame.UpVector
	local up = if math.abs(direction.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis

	-- the joint's frame at the towed ball, with its X axis along the bar: a ball socket measures its swing
	-- limit from that axis, and the two sides start out identical, so the joint starts with no strain
	local endFrame = CFrame.lookAt(towedTip, towedTip + direction, up) * CFrame.Angles(0, math.pi / 2, 0)

	local bar = Instance.new("Part")
	bar.Name = "Drawbar"
	bar.Size = Vector3.new(settings.BarThickness, settings.BarThickness, math.max(length, 0.1))
	bar.CFrame = CFrame.lookAt((towerTip + towedTip) / 2, (towerTip + towedTip) / 2 + direction, up)
	bar.Color = BAR_COLOR
	bar.Material = Enum.Material.Metal
	bar.TopSurface = Enum.SurfaceType.Smooth
	bar.BottomSurface = Enum.SurfaceType.Smooth
	bar.Anchored = false
	bar.Massless = true -- it adds no weight to the tower
	bar.CanCollide = false
	bar.CanQuery = false
	bar.CanTouch = false
	bar.Parent = towerHitch

	local weld = Instance.new("WeldConstraint")
	weld.Name = "Weld"
	weld.Part0 = bar
	weld.Part1 = towerHitch
	weld.Parent = bar

	local barEnd = Instance.new("Attachment")
	barEnd.Name = "BarEnd"
	barEnd.Parent = bar
	barEnd.WorldCFrame = endFrame

	local towAttachment = Instance.new("Attachment")
	towAttachment.Name = "TowAttachment"
	towAttachment.Parent = towedHitch
	towAttachment.WorldCFrame = endFrame

	local socket = Instance.new("BallSocketConstraint")
	socket.Name = "Coupling"
	socket.Attachment0 = barEnd
	socket.Attachment1 = towAttachment
	socket.LimitsEnabled = true
	socket.UpperAngle = settings.SwingAngle
	socket.TwistLimitsEnabled = true
	socket.TwistLowerAngle = -settings.TwistLimit
	socket.TwistUpperAngle = settings.TwistLimit
	socket.MaxFrictionTorque = settings.Friction
	socket.Restitution = 0
	socket.Visible = false
	socket.Parent = bar
	return bar, towAttachment
end

return HitchLinks
