--[[
	Towline
	Which vehicles a driver controls through Control Hitches: everything towed by one, and by any
	Control Hitch on those in turn. Used by the client (joints) and the server (weapons).
]]

local Towline = {}

function Towline.controlled(root: Instance): { Model }
	local found: { Model } = {}
	local seen = { [root] = true }
	local queue = { root }
	local i = 1
	while queue[i] do
		for _, hitch in queue[i]:GetChildren() do
			if hitch:GetAttribute("Control") ~= true then
				continue
			end
			local link = hitch:FindFirstChild("Drawbar")
			local towed = link and link:FindFirstChild("Towed")
			local other = towed and towed:IsA("ObjectValue") and towed.Value
			local vehicle = other and other.Parent
			if vehicle and vehicle:IsA("Model") and not seen[vehicle] then
				seen[vehicle] = true
				table.insert(found, vehicle)
				table.insert(queue, vehicle)
			end
		end
		i += 1
	end
	return found
end

return Towline
