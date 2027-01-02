--[[
	LinkLines
	Build mode: a thin line between the two ends of every paired ram and rope, since the real rod or
	rope only exists once you leave build mode.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Links = require(ReplicatedStorage:WaitForChild("Vehicles").Links)
local PreviewBar = require(script.Parent.PreviewBar)

local LinkLines = {}

local KINDS = {
	{ "ram", "rammount", Color3.fromRGB(230, 180, 60) },
	{ "ropeend", "ropeend", Color3.fromRGB(200, 170, 130) },
}

local bars = {}

-- Call every frame; nil hides them all
function LinkLines.update(vehicle: Model?)
	local used = 0
	if vehicle then
		for _, kind in KINDS do
			for _, pair in Links.pairs(vehicle, kind[1], kind[2]) do
				used += 1
				bars[used] = bars[used] or PreviewBar.new()
				bars[used]:between(pair[1].Position, pair[2].Position, 0.2, kind[3])
			end
		end
	end
	for index = used + 1, #bars do
		bars[index]:hide()
	end
end

return LinkLines
