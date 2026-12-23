--[[
	Respawn
	Remembers everything held on through a Respawner when the vehicle leaves build mode. When any of it
	is fired or destroyed, it comes back after Config.Weapons.RespawnDelay (at once on entering build mode).
	A destroyed Respawner brings nothing back.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Drivetrain = require(Shared.Drivetrain)

local Assembly = require(script.Parent.Assembly)
local Damage = require(script.Parent.Damage)
local Hinges = require(script.Parent.Hinges)

local Respawn = {}

type Record = {
	part: BasePart,
	itemId: string,
	offset: CFrame, -- from the Respawner
	size: Vector3,
	attributes: { [string]: any },
	group: number,
	headUid: number?, -- for a joint: the Uid of its head, which the arm's parts use as their group
}
type Pad = { pad: BasePart, group: number, records: { Record }, due: number? }

local vehicles: { [Model]: { Pad } } = {}

local function snapshot(vehicle: Model): { Pad }
	local pads = {}
	local taken = {} -- a part belongs to one Respawner only
	for _, pad in vehicle:GetChildren() do
		if pad:GetAttribute("Kind") ~= "respawner" then
			continue
		end
		local waiting = {}
		for _, part in Assembly.heldBy(vehicle, pad) do
			if not taken[part] and typeof(part:GetAttribute("ItemId")) == "string" then
				table.insert(waiting, part)
				taken[part] = true
			end
		end
		-- order outward from the pad, so each part has something to weld to when it comes back
		local ordered, placed = {}, { [pad] = true }
		while #waiting > 0 do
			local pick = 1
			for index, part in waiting do
				local found = false
				for _, other in Assembly.touching(vehicle, part) do
					if placed[other] then
						found = true
						break
					end
				end
				if found then
					pick = index
					break
				end
			end
			local part = table.remove(waiting, pick)
			placed[part] = true
			local head = Hinges.headOf(part)
			if head then
				placed[head] = true
			end
			table.insert(ordered, {
				part = part,
				itemId = part:GetAttribute("ItemId"),
				offset = pad.CFrame:ToObjectSpace(part.CFrame),
				size = part.Size,
				attributes = part:GetAttributes(),
				group = part:GetAttribute("Group") or 0,
				headUid = head and head:GetAttribute("Uid"),
			})
		end
		if #ordered > 0 then
			table.insert(pads, { pad = pad, group = pad:GetAttribute("Group") or 0, records = ordered })
		end
	end
	return pads
end

local function restore(vehicle: Model, pad: Pad)
	local groups = { [pad.group] = pad.pad:GetAttribute("Group") or 0 }
	local madeJoint = false
	for _, record in pad.records do
		if record.part.Parent == vehicle then
			continue
		end
		local part, head = Assembly.restore(
			vehicle,
			record.itemId,
			pad.pad.CFrame * record.offset,
			record.size,
			record.attributes,
			groups[record.group] or record.group
		)
		record.part = part
		if part:IsA("Seat") then
			part.Disabled = vehicle:GetAttribute("Building") == true
		end
		Damage.watchPart(vehicle, part)
		if head then
			madeJoint = true
			local uid = head:GetAttribute("Uid")
			if record.headUid then
				-- arm parts were saved under the old head's Uid
				for _, other in pad.records do
					if other.group == record.headUid then
						other.group = uid
					end
				end
			end
			record.headUid = uid
			Damage.watchPart(vehicle, head)
		end
	end
	if madeJoint then
		-- new heads start anchored, which would pin a moving vehicle in place
		if vehicle:GetAttribute("Building") then
			Hinges.freeze(vehicle)
		else
			Hinges.release(vehicle)
		end
	end
	Drivetrain.refresh(vehicle)
end

local function track(vehicle: Instance)
	if not vehicle:IsA("Model") then
		return
	end
	local function update()
		if vehicle:GetAttribute("Building") == false then
			vehicles[vehicle] = snapshot(vehicle)
			return
		end
		for _, pad in vehicles[vehicle] or {} do
			if pad.pad.Parent == vehicle then
				restore(vehicle, pad)
			end
		end
		vehicles[vehicle] = nil
	end
	-- deferred: let the build mode change finish first
	vehicle:GetAttributeChangedSignal("Building"):Connect(function()
		task.defer(update)
	end)
	vehicle.Destroying:Connect(function()
		vehicles[vehicle] = nil
	end)
	task.defer(update)
end

local function check()
	for vehicle, pads in vehicles do
		for _, pad in pads do
			if pad.pad.Parent ~= vehicle then
				continue
			end
			local missing = false
			for _, record in pad.records do
				if record.part.Parent ~= vehicle then
					missing = true
					break
				end
			end
			if not missing then
				pad.due = nil
			elseif not pad.due then
				pad.due = os.clock() + Config.Weapons.RespawnDelay
			elseif os.clock() >= pad.due then
				pad.due = nil
				-- one broken record must not stop respawning for the whole server
				local ok, err = pcall(restore, vehicle, pad)
				if not ok then
					warn(`[ModularVehicles] respawn failed: {err}`)
				end
			end
		end
	end
end

function Respawn.init()
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		track(vehicle)
	end
	CollectionService:GetInstanceAddedSignal(Config.Tags.Vehicle):Connect(track)
	task.spawn(function()
		while true do
			task.wait(0.5)
			check()
		end
	end)
end

return Respawn
