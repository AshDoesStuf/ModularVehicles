--[[
	LinkTool
	Placing a two-click item in build mode: the first click is remembered, the second sends both to the
	server. A right click (without turning the camera) or changing tool forgets the first.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Catalog = require(Shared.Catalog)
local Links = require(Shared.Links)
local Placement = require(Shared.Placement)
local Remotes = require(Shared.Remotes)

local Ghost = require(script.Parent.Ghost)
local PreviewBar = require(script.Parent.PreviewBar)

local LinkTool = {}

local VALID = Color3.fromRGB(90, 220, 130)
local INVALID = Color3.fromRGB(235, 90, 90)

-- the first click, kept in its part's own space so it follows the part
local pending: { vehicle: Model, itemId: string, part: BasePart, position: Vector3, normal: Vector3 }? = nil
local bar = PreviewBar.new()

local function clickOf(hit: RaycastResult): Links.Click
	return { part = hit.Instance :: BasePart, position = hit.Position, normal = hit.Normal }
end

-- The remembered click in world space, or nil once it no longer applies
local function first(vehicle: Model, itemId: string): Links.Click?
	local saved = pending
	if not saved or saved.vehicle ~= vehicle or saved.itemId ~= itemId or not saved.part:IsDescendantOf(vehicle) then
		pending = nil
		return nil
	end
	local frame = saved.part.CFrame
	return { part = saved.part, position = frame:PointToWorldSpace(saved.position), normal = frame:VectorToWorldSpace(saved.normal) }
end

-- Forgets the first click. True if there was one.
function LinkTool.cancel(): boolean
	local had = pending ~= nil
	pending = nil
	return had
end

-- Call when another tool is in hand
function LinkTool.clear()
	pending = nil
	bar:hide()
end

-- Draws the preview for this frame and returns the status line. Owns the ghosts while it runs.
function LinkTool.update(vehicle: Model, hit: RaycastResult?, itemId: string, snap): string
	local spec = Links.spec(itemId)
	local name = Catalog.Items[itemId].Name
	local start = first(vehicle, itemId)
	Ghost.hideFrom(1)
	bar:hide()

	if not start then
		if not hit then
			return `{name}: click the first point on your build`
		end
		if spec.Span then
			local point, reason = Links.point(vehicle, clickOf(hit), snap)
			if not point then
				return reason :: string
			end
			bar:place(CFrame.new(point), Vector3.one * spec.Thickness, VALID)
		else
			local result = Placement.resolve(vehicle, spec.First, hit.Instance :: BasePart, hit.Position, hit.Normal, 0, snap)
			if result.cframe then
				Ghost.show(1, spec.First, result.cframe, result.valid)
			end
			if not result.valid then
				return result.reason
			end
		end
		return `{name}: click the first point   (not mirrored)`
	end

	-- the first end stays put while the second follows the cursor
	local marker
	if spec.Span then
		marker = Links.point(vehicle, start, snap)
	else
		local result = Placement.resolve(vehicle, spec.First, start.part, start.position, start.normal, 0, snap)
		if result.cframe then
			Ghost.show(1, spec.First, result.cframe, result.valid)
			marker = result.cframe.Position
		end
	end
	local waiting = `{name}: click the second point   [right-click] cancel`
	if not hit then
		if marker and spec.Span then
			bar:place(CFrame.new(marker), Vector3.one * spec.Thickness, VALID)
		end
		return waiting
	end

	local plan = Links.plan(vehicle, itemId, start, clickOf(hit), snap)
	local color = if plan.valid then VALID else INVALID
	if plan.cframe then
		bar:place(plan.cframe, plan.size, color)
	elseif plan.second and plan.second.cframe then
		Ghost.show(2, spec.Second, plan.second.cframe, plan.valid)
		if marker then
			bar:between(marker, plan.second.cframe.Position, 0.2, color)
		end
	end
	return if plan.valid then `{waiting}   {string.format("%.1f", plan.length)} studs` else plan.reason
end

function LinkTool.click(vehicle: Model, hit: RaycastResult, itemId: string, snap)
	local spec = Links.spec(itemId)
	local start = first(vehicle, itemId)
	if start then
		local second = clickOf(hit)
		if Links.plan(vehicle, itemId, start, second, snap).valid then
			Remotes.PlaceLink:FireServer(itemId, start, second, snap)
			pending = nil
		end
		return -- an illegal second click keeps the first
	end

	local part = hit.Instance :: BasePart
	local ok
	if spec.Span then
		ok = Links.point(vehicle, clickOf(hit), snap) ~= nil
	else
		ok = Placement.resolve(vehicle, spec.First, part, hit.Position, hit.Normal, 0, snap).valid
	end
	if ok then
		pending = {
			vehicle = vehicle,
			itemId = itemId,
			part = part,
			position = part.CFrame:PointToObjectSpace(hit.Position),
			normal = part.CFrame:VectorToObjectSpace(hit.Normal),
		}
	end
end

return LinkTool
