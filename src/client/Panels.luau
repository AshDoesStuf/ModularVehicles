--[[
	Panels
	Keeps the panels down the top right (Garage, Settings) from opening on top of each other: a panel
	calls Panels.opened(name) when it opens, and every other registered panel is closed.

	  Panels.register("garage", function() ... hide it ... end)
	  Panels.opened("garage")
]]

local Panels = {}

local closers: { [string]: () -> () } = {}

function Panels.register(name: string, close: () -> ())
	closers[name] = close
end

function Panels.opened(name: string)
	for other, close in closers do
		if other ~= name then
			close()
		end
	end
end

return Panels
