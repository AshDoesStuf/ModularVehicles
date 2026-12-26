--[[
	Transmission behaviour: an automatic gearbox.

	Gear ratios are spread geometrically from LowRatio (1st, launch) to HighRatio (top gear).
	A ratio multiplies the engine's drive force and divides its top speed, so low gears pull hard
	but run out of speed and high gears do the opposite. The box upshifts near the top of the
	current gear and downshifts well below it (hysteresis, so it doesn't hunt between gears).

	With no transmission the engine drives the wheels directly: one fixed ratio, and only a
	fraction of its output (Config.Drive.DirectDrive). If several transmissions are fitted, the
	one with the most gears is used.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local Transmission = {}

local UPSHIFT_AT = 0.88 -- fraction of the current gear's top speed
local DOWNSHIFT_AT = 0.7 -- fraction of the lower gear's top speed

local function ratioOf(low: number, high: number, gears: number, index: number): number
	if gears <= 1 then
		return low
	end
	return low * (high / low) ^ ((index - 1) / (gears - 1))
end

function Transmission.prepare(ctx, transmissions)
	local best
	for _, transmission in transmissions do
		if not best or (transmission:GetAttribute("Gears") or 1) > (best:GetAttribute("Gears") or 1) then
			best = transmission
		end
	end

	if not best then
		local direct = Config.Drive.DirectDrive
		ctx.gear = 1
		ctx.driveLoss = direct.Thrust
		ctx.speedScale = direct.TopSpeed
		ctx.gearIndex = 0
		return
	end

	local gears = math.max(math.floor(best:GetAttribute("Gears") or 4), 1)
	local low = best:GetAttribute("LowRatio") or 1.6
	local high = best:GetAttribute("HighRatio") or 0.85
	local top = math.max(ctx.engineTopSpeed, 1)
	local speed = math.abs(ctx.forwardSpeed)

	local state = ctx.gearState
	local index = math.clamp(state.index or 1, 1, gears)
	while index < gears and speed > top / ratioOf(low, high, gears, index) * UPSHIFT_AT do
		index += 1
	end
	while index > 1 and speed < top / ratioOf(low, high, gears, index - 1) * DOWNSHIFT_AT do
		index -= 1
	end
	-- a Computer program can hold a gear
	local wanted = ctx.wantedGear
	if wanted and wanted >= 1 then
		index = math.clamp(math.floor(wanted), 1, gears)
	end
	state.index = index

	ctx.gear = ratioOf(low, high, gears, index)
	ctx.gearIndex = index
	ctx.gearCount = gears
end

return Transmission
