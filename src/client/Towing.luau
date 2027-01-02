--[[
	Towing
	Keeps the wheels of whatever is hitched to the driven vehicle working. Wheels are frictionless parts:
	all their suspension and grip comes from the client's behaviours, which otherwise only run for the
	vehicle being driven. Without this a trailer slides like it is on ice and swings the tow vehicle round.
	The server already gives this client the trailer's network ownership (see server/Hitches).
]]

local VehicleSession = require(script.Parent.VehicleSession)

local Towing = {}

local sessions = {} -- [towed vehicle] = VehicleSession

-- The vehicle at the far end of this hitch's coupling, whether the hitch tows or is towed
local function partnerOf(hitch: Instance): Model?
	local link = hitch:FindFirstChild("Drawbar")
	local value = if link then link:FindFirstChild("Towed") else hitch:FindFirstChild("TowedBy")
	local other = value and value:IsA("ObjectValue") and value.Value
	return if other and other.Parent and other.Parent:IsA("Model") then other.Parent else nil
end

-- Every vehicle joined to `root`, directly or down a chain
local function coupledTo(root: Model): { [Model]: boolean }
	local found = { [root] = true }
	local queue = { root }
	local i = 1
	while queue[i] do
		for _, child in queue[i]:GetChildren() do
			if child:GetAttribute("Kind") == "hitch" then
				local other = partnerOf(child)
				if other and not found[other] then
					found[other] = true
					table.insert(queue, other)
				end
			end
		end
		i += 1
	end
	found[root] = nil
	return found
end

-- controlled = the vehicles behind a Control Hitch; joints = the hinge input for them (nil: hold still)
function Towing.step(dt: number, driven: Model, character: Model?, controlled: { Model }, joints: { [number]: number }?)
	local towed = coupledTo(driven)

	for vehicle, session in sessions do
		if not towed[vehicle] then
			session:destroy()
			sessions[vehicle] = nil
		end
	end

	for vehicle in towed do
		if not vehicle.PrimaryPart then
			continue
		end
		local session = sessions[vehicle]
		if not session then
			session = VehicleSession.new(vehicle, nil, character)
			sessions[vehicle] = session
		end
		session:setCharacter(character)
		session:stepPassive(dt, if table.find(controlled, vehicle) then joints or {} else nil)
	end
end

-- The modules of all the controlled vehicles together, by Kind (for the key hints)
function Towing.modules(controlled: { Model }): { [string]: { BasePart } }
	local merged = { hinge = {}, motor = {}, piston = {}, ram = {}, bolt = {}, cannon = {}, saw = {}, flamethrower = {}, loader = {} }
	for _, vehicle in controlled do
		local session = sessions[vehicle]
		if session and session.scan then
			for kind, list in merged do
				table.move(session.scan.modules[kind], 1, #session.scan.modules[kind], #list + 1, list)
			end
		end
	end
	return merged
end

function Towing.clear()
	for _, session in sessions do
		session:destroy()
	end
	table.clear(sessions)
end

return Towing
