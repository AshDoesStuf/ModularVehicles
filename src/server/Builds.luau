--[[
	Builds
	Free building's joining and splitting. Parts that touch are one build; pieces that come apart
	become builds of their own.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Drivetrain = require(Shared.Drivetrain)
local Grid = require(Shared.Grid)

local Assembly = require(script.Parent.Assembly)
local Hinges = require(script.Parent.Hinges)
local Structure = require(script.Parent.Structure)
local VehicleService = require(script.Parent.VehicleService)

local Builds = {}

local function partsOf(vehicle: Model): { BasePart }
	local list = {}
	for _, child in vehicle:GetChildren() do
		if child:IsA("BasePart") and (child:GetAttribute("Uid") or 0) > 1 then
			table.insert(list, child)
		end
	end
	table.sort(list, function(a, b)
		return a:GetAttribute("Uid") < b:GetAttribute("Uid")
	end)
	return list
end

-- Moves every part of free build `from` into `into`, and welds the two where they touch
local function absorb(into: Model, from: Model)
	local moving = partsOf(from)
	local next = into:GetAttribute("NextUid")
	local uids = {}
	for _, part in moving do
		uids[part:GetAttribute("Uid")] = next
		next += 1
	end
	into:SetAttribute("NextUid", next)

	local frame = (into.PrimaryPart :: BasePart).CFrame
	local origin = from.PrimaryPart :: BasePart
	local originWeld = origin:FindFirstChild("OriginWeld")
	if originWeld then
		originWeld:Destroy()
	end

	local moved = {}
	for _, part in moving do
		part:SetAttribute("Uid", uids[part:GetAttribute("Uid")])
		local group = part:GetAttribute("Group") or 0
		if group ~= 0 then
			part:SetAttribute("Group", uids[group] or 0)
		end
		part:SetAttribute("Heart", nil)
		part.Parent = into
		moved[part] = true
	end
	if from:GetAttribute("LoadedCargo") then
		into:SetAttribute("LoadedCargo", true) -- joining it to something else doesn't free up the Loader
	end
	VehicleService.remove(from)

	for _, part in moving do
		for _, other in Assembly.touching(into, part) do
			if not moved[other] and (other:GetAttribute("Group") or 0) == (part:GetAttribute("Group") or 0) then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = part
				weld.Part1 = other
				weld.Parent = part
			end
		end
		if part:GetAttribute("Kind") == "block" and Grid.isAligned(frame, part.CFrame) then
			Assembly.cutWelds(into, part)
			Grid.squareUp(frame, part)
			Assembly.weldToTouching(into, part)
		end
	end
	Structure.tie(into)
	for _, part in moving do
		if part:GetAttribute("Kind") == "wheel" then
			Drivetrain.setupRollSign(into, part)
		end
	end
	Drivetrain.refresh(into)
end

-- One of the player's other builds (in build mode) that `vehicle` touches and hasn't been refused
local function neighbour(player: Player, vehicle: Model, refused: { [Model]: boolean }): Model?
	local others = {}
	for _, other in VehicleService.list(player) do
		if other ~= vehicle and other:GetAttribute("Building") and not refused[other] then
			table.insert(others, other)
		end
	end
	if #others == 0 then
		return nil
	end
	local margin = Vector3.one * Config.Build.TouchMargin * 2
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = others
	for _, part in partsOf(vehicle) do
		local hit = workspace:GetPartBoundsInBox(part.CFrame, part.Size + margin, params)[1]
		if hit then
			return hit.Parent :: Model
		end
	end
	return nil
end

-- Joins `vehicle` with any of the player's builds it now touches. Returns the reason if one couldn't join.
function Builds.join(player: Player, vehicle: Model): string?
	local refused: { [Model]: boolean } = {}
	local reason
	while true do
		local other = neighbour(player, vehicle, refused)
		if not other then
			return reason
		end
		-- a ready-made core can't be moved into another build, so it is the one that stays
		local into, from = vehicle, other
		if not Structure.isVirtual(from) then
			into, from = from, into
		end
		if not Structure.isVirtual(from) then
			refused[other] = true
		elseif into:FindFirstChild("DriverSeat") and from:FindFirstChild("DriverSeat") then
			refused[other] = true
			reason = "Not joined: each build already has a Driver Seat"
		elseif Assembly.hasLoader(into) and Assembly.hasLoader(from) then
			refused[other] = true
			reason = "Not joined: each build already has a Loader"
		elseif Assembly.countParts(into) + Assembly.countParts(from) > Config.Build.MaxPartsPerVehicle then
			refused[other] = true
			reason = "Not joined: that would pass the part limit"
		else
			absorb(into, from)
			vehicle = into
			VehicleService.select(player, into:GetAttribute("VehicleId"))
		end
	end
end

-- Would removing these parts leave the player with more vehicles than they may have? Call it before
-- anything is removed. It can overcount a joint's arm, which may weld back on once the joint is gone.
function Builds.splitExceedsLimit(player: Player, vehicle: Model, removing: { BasePart }): boolean
	local gone = {}
	for _, part in removing do
		gone[part] = true
		local head = Hinges.headOf(part)
		if head then
			gone[head] = true
		end
	end

	local links = Structure.links(vehicle)
	for part, neighbours in links do
		for index = #neighbours, 1, -1 do
			if gone[neighbours[index]] then
				table.remove(neighbours, index)
			end
		end
	end

	local origin = if Structure.isVirtual(vehicle) then vehicle.PrimaryPart else nil
	local seen, pieces = {}, 0
	for _, child in vehicle:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("Uid") ~= nil and child ~= origin and not gone[child] and not seen[child] then
			pieces += 1
			for part in Structure.reach(links, child) do
				seen[part] = true
			end
		end
	end

	local added = pieces - 1 -- one piece stays as this vehicle
	return added > 0 and #VehicleService.list(player) + added > Config.Vehicles.MaxPerPlayer
end

-- Turns every piece that is no longer attached to the heart into a build of its own
function Builds.split(vehicle: Model)
	local player = Players:GetPlayerByUserId(vehicle:GetAttribute("OwnerId") or 0)
	local heart = Structure.heart(vehicle)
	if not player or not heart then
		return
	end
	for _, piece in Structure.pieces(vehicle) do
		if piece[heart] then
			continue
		end
		local other = VehicleService.addBuild(player, vehicle)
		for part in piece do
			part:SetAttribute("Heart", nil)
			part.Parent = other
		end
		Structure.tie(other)
		Drivetrain.refresh(other)
	end
	Drivetrain.refresh(vehicle)
end

return Builds
