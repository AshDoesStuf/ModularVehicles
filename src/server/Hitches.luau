--[[
	Hitches
	The server side of the Tow Hitch module: couple one of a player's vehicles to another, and let go.

	A hitch is a small block with a ball on top (Catalog `hitch`). Press Config.Keys.Hitch while driving:
	if the vehicle is coupled to anything, every coupling it is part of is released; otherwise the nearest
	free hitch ball of the player's OTHER vehicles (within Config.Hitch.Range) is coupled to the nearest
	free one on this vehicle. Only the player's own vehicles ever couple, and the client only says which
	vehicle it is driving, so there is nothing else to spoof.

	How a coupling is built (see HitchLinks): the driven vehicle TOWS and the other is TOWED. The tow hitch's
	Rope property decides between a slack rope (the default, reaches Config.Hitch.RopeRange, no stiffness: a
	copter can hover with a car hanging from it) and a rigid bar. With a bar, a thin massless drawbar is
	welded to the tower's hitch and runs to the middle of the towed hitch's ball, where a BallSocketConstraint
	joins it to the towed vehicle. The joint starts exactly at rest (the bar's end and the towed ball sit at
	the same point, with the same orientation), so nothing snaps together, and its limits are measured from
	the way the two were lined up: Config.Hitch.SwingAngle is the most the towed vehicle can swing away from
	the bar (a jackknife limit) and TwistLimit the most it can roll about it. A ball joint carries load, so
	a trailer is held up by it the way a real one is. A rod would not.

	Bookkeeping (all on the hitches themselves, so blueprints and removal need no special case):
	  tower hitch    child part "Drawbar" (children: Weld, BarEnd, Coupling, and an ObjectValue "Towed")
	  towed hitch    child Attachment "TowAttachment" and an ObjectValue "TowedBy" (the tower hitch)
	  both hitches   attribute Coupled = true (the client's hint reads it)
	Everything is torn down from the Destroying events of the drawbar and the towed attachment, so a
	coupling also ends cleanly when either hitch is removed or either vehicle is destroyed.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local HitchLinks = require(script.Parent.HitchLinks)
local VehicleService = require(script.Parent.VehicleService)

local Hitches = {}

local lastPress: { [Player]: number } = {}

local function notify(player: Player, text: string)
	Remotes.Notify:FireClient(player, text)
end

-- The tow hitches on a vehicle
local function hitchesOf(vehicle: Model): { BasePart }
	local list = {}
	for _, child in vehicle:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("Kind") == "hitch" then
			table.insert(list, child)
		end
	end
	return list
end

local function isCoupled(hitch: BasePart): boolean
	return hitch:GetAttribute("Coupled") == true
end

-- The free hitch of `vehicle` and the free hitch of one of `others` whose balls are closest, if any are
-- within range. Returns the vehicle's hitch, the other hitch and the other hitch's vehicle.
local function nearestPair(vehicle: Model, others: { Model }): (BasePart?, BasePart?, Model?)
	local bestMine, bestTheirs, bestVehicle
	local bestDistance = math.huge
	for _, mine in hitchesOf(vehicle) do
		if not isCoupled(mine) then
			local tip = HitchLinks.tipOf(mine)
			local limit = HitchLinks.range(mine) -- a rope reaches further: it needs no lining up
			for _, other in others do
				for _, theirs in hitchesOf(other) do
					local distance = (HitchLinks.tipOf(theirs) - tip).Magnitude
					if not isCoupled(theirs) and distance <= limit and distance < bestDistance then
						bestMine, bestTheirs, bestVehicle = mine, theirs, other
						bestDistance = distance
					end
				end
			end
		end
	end
	return bestMine, bestTheirs, bestVehicle
end

-- Moves the trailer so its ball sits on `target`, turned (about the vertical only) so that the two
-- hitches face each other
local function snap(towerHitch: BasePart, towedHitch: BasePart, trailer: Model, target: Vector3)
	local body = trailer.PrimaryPart
	if body and not body.Anchored then
		pcall(function()
			body:SetNetworkOwner(nil) -- so the move isn't overwritten by a client
		end)
	end
	local flat = Vector3.new(1, 0, 1)
	local wanted = -towerHitch.CFrame.UpVector * flat
	local facing = towedHitch.CFrame.UpVector * flat
	local yaw = 0
	if wanted.Magnitude > 0.3 and facing.Magnitude > 0.3 then
		yaw = math.atan2(facing:Cross(wanted).Y, facing:Dot(wanted))
	end
	local move = CFrame.new(target) * CFrame.Angles(0, yaw, 0) * CFrame.new(-HitchLinks.tipOf(towedHitch))
	trailer:PivotTo(move * trailer:GetPivot())
	for _, part in trailer:GetDescendants() do
		if part:IsA("BasePart") and not part.Anchored then
			part.AssemblyLinearVelocity = Vector3.zero
			part.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

-- Joins two hitches with a ball joint, a rope or a rigid bar (HitchLinks), as the tow hitch is set up. The first tows the second.
local function couple(player: Player, towerHitch: BasePart, towedHitch: BasePart, towedVehicle: Model)
	local build = if HitchLinks.isBall(towerHitch)
		then HitchLinks.ball
		elseif HitchLinks.isRope(towerHitch) then HitchLinks.rope
		else HitchLinks.bar
	local link, towAttachment = build(towerHitch, towedHitch)

	local towed = Instance.new("ObjectValue")
	towed.Name = "Towed"
	towed.Value = towedHitch
	towed.Parent = link

	local towedBy = Instance.new("ObjectValue")
	towedBy.Name = "TowedBy"
	towedBy.Value = towerHitch
	towedBy.Parent = towedHitch

	towerHitch:SetAttribute("Coupled", true)
	towedHitch:SetAttribute("Coupled", true)

	-- The player's client simulates the tower (it is driving it); give it the trailer as well, so the
	-- two halves of the coupling are simulated in one place
	local body = towedVehicle.PrimaryPart
	-- A moment later, so a trailer that was just moved has reached the client first
	task.delay(0.2, function()
		if towedHitch:GetAttribute("Coupled") and body and body.Parent and not body.Anchored then
			pcall(function()
				body:SetNetworkOwner(player)
			end)
		end
	end)

	-- Everything that ends a coupling funnels through here, once
	local ended = false
	local function unlink()
		if ended then
			return
		end
		ended = true
		if link.Parent then
			link:Destroy()
		end
		if towerHitch.Parent then
			towerHitch:SetAttribute("Coupled", nil)
			local ropeEnd = towerHitch:FindFirstChild("RopeEnd")
			if ropeEnd then
				ropeEnd:Destroy()
			end
		end
		if towedHitch.Parent then
			towedHitch:SetAttribute("Coupled", nil)
			for _, name in { "TowAttachment", "TowedBy" } do
				local leftover = towedHitch:FindFirstChild(name)
				if leftover then
					leftover:Destroy()
				end
			end
		end
		-- hand the trailer's physics back to Roblox
		local trailerBody = towedVehicle.PrimaryPart
		if trailerBody and trailerBody.Parent and not trailerBody.Anchored then
			pcall(function()
				trailerBody:SetNetworkOwnershipAuto()
			end)
		end
	end
	link.Destroying:Connect(unlink)
	towAttachment.Destroying:Connect(unlink)
end

-- Lets go of every coupling this vehicle is part of, whether it is towing or being towed. Returns how many.
function Hitches.release(vehicle: Model): number
	local count = 0
	for _, hitch in hitchesOf(vehicle) do
		local bar = hitch:FindFirstChild("Drawbar") -- this hitch tows...
		if not bar then
			local link = hitch:FindFirstChild("TowedBy") -- ...or is towed
			local tower = if link and link:IsA("ObjectValue") then link.Value else nil
			bar = if tower then tower:FindFirstChild("Drawbar") else nil
		end
		if bar then
			bar:Destroy() -- its Destroying event clears both ends
			count += 1
		elseif isCoupled(hitch) then
			hitch:SetAttribute("Coupled", nil) -- a flag with nothing behind it
		end
	end
	return count
end

local function onToggle(player: Player, vehicleArg: any)
	if typeof(vehicleArg) ~= "Instance" or not vehicleArg:IsA("Model") then
		return
	end
	local now = os.clock()
	if now - (lastPress[player] or 0) < Config.Hitch.Cooldown then
		return
	end
	lastPress[player] = now

	local vehicle = vehicleArg
	local garage = VehicleService.list(player)
	if not table.find(garage, vehicle) then
		return -- not one of this player's vehicles
	end
	if #hitchesOf(vehicle) == 0 then
		notify(player, "That vehicle has no Tow Hitch module")
		return
	end
	if Hitches.release(vehicle) > 0 then
		notify(player, "Hitch released")
		return
	end
	if vehicle:GetAttribute("Held") then
		return
	end
	if vehicle:GetAttribute("Building") then
		notify(player, "Leave build mode before coupling")
		return
	end

	local others = {}
	for _, other in garage do
		if other ~= vehicle and not other:GetAttribute("Held") then
			table.insert(others, other)
		end
	end
	local mine, theirs, trailer = nearestPair(vehicle, others)
	if not mine or not theirs or not trailer then
		notify(player, "No free hitch of yours in reach")
		return
	end

	-- a vehicle that is still in build mode is anchored: let it go so it can be pulled
	if trailer:GetAttribute("Building") or trailer.PrimaryPart.Anchored then
		VehicleService.setBuilding(trailer, false, true)
	end
	-- A ball or bar coupling starts with the trailer straight behind: a bar welded on at an angle, or
	-- joint limits centred on a crooked trailer, would steer the tow vehicle for as long as it was coupled
	if not HitchLinks.isRope(mine) or HitchLinks.isBall(mine) then
		if vehicle.PrimaryPart.AssemblyLinearVelocity.Magnitude > Config.Hitch.SnapMaxSpeed then
			notify(player, "Stop before coupling")
			return
		end
		for _, hitch in hitchesOf(trailer) do
			if isCoupled(hitch) then
				notify(player, "That trailer is already towing something: couple from the front of the chain back")
				return
			end
		end
		local tip = HitchLinks.tipOf(mine)
		local reach = 0 -- ball: the two meet
		if not HitchLinks.isBall(mine) then
			-- bar: straight out of the tow hitch, long enough that the two hitch blocks can't overlap
			reach = math.max((HitchLinks.tipOf(theirs) - tip).Magnitude, Config.Hitch.TipOffset * 2 + 0.5)
		end
		snap(mine, theirs, trailer, tip + mine.CFrame.UpVector * reach)
	end
	couple(player, mine, theirs, trailer)
	notify(player, "Hitch coupled")
end

function Hitches.init()
	Remotes.ToggleHitch.OnServerEvent:Connect(onToggle)

	-- Flipping a vehicle upright moves it in one go, which would yank a coupled trailer along with it
	Remotes.ResetVehicle.OnServerEvent:Connect(function(player: Player)
		local vehicle = VehicleService.get(player)
		if vehicle then
			Hitches.release(vehicle)
		end
	end)

	-- Build mode anchors and moves a vehicle, so a vehicle going into it lets go of whatever it is coupled to
	local function watch(vehicle: Instance)
		if vehicle:IsA("Model") then
			vehicle:GetAttributeChangedSignal("Building"):Connect(function()
				if vehicle:GetAttribute("Building") then
					Hitches.release(vehicle)
				end
			end)
		end
	end
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		watch(vehicle)
	end
	CollectionService:GetInstanceAddedSignal(Config.Tags.Vehicle):Connect(watch)

	Players.PlayerRemoving:Connect(function(player)
		lastPress[player] = nil
	end)
end

return Hitches
