--[[
	Groups
	Group mode while driving. Normally every key pair works at once (R / T moves group 1, G / H group 2,
	V / N group 3). In group mode only ONE group is selected, and the first key pair (R / T) moves just
	that group; the other groups ignore the keys. That also reaches groups that have no key pair of
	their own, and means a vehicle with lots of arms doesn't need lots of keys.

	This module is only the state (on / off, which group). DriveController feeds it the groups that
	exist on the vehicle, and GroupPanel shows it.
]]

local Groups = {}

local on = false
local selected = 1

function Groups.isOn(): boolean
	return on
end

function Groups.selected(): number
	return selected
end

function Groups.setOn(value: boolean)
	on = value
end

function Groups.toggle()
	on = not on
end

function Groups.select(channel: number)
	selected = channel
end

-- `used` is the ascending list of groups that have at least one joint. If the selected group has
-- gone (its joints were removed), move to the nearest one above it, else the highest.
function Groups.clamp(used: { number })
	if #used == 0 or table.find(used, selected) then
		return
	end
	for _, channel in used do
		if channel >= selected then
			selected = channel
			return
		end
	end
	selected = used[#used]
end

-- Selects the next (+1) or previous (-1) group, wrapping round
function Groups.step(used: { number }, delta: number)
	if #used == 0 then
		return
	end
	local index = table.find(used, selected) or 1
	selected = used[(index - 1 + delta) % #used + 1]
end

-- `direct` is what the key pairs say: { [channel] = -1..1 }. In group mode only the selected group
-- gets input, and it takes the first pair's value.
function Groups.apply(direct: { [number]: number }): { [number]: number }
	if not on then
		return direct
	end
	return { [selected] = direct[1] or 0 }
end

return Groups
