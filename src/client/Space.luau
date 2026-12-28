--[[
	Space
	Finds room on screen by looking at what is really there, so things that must not overlap a panel
	still work after it is resized or moved (in code or in a design, see Skin).

	  Space.panels(exclude)  -> the boxes of every visible panel on screen, except `exclude`'s own
	  Space.past(boxes, x, top, bottom, width, gap) -> the first x, going right from x, where a box of
	      that width between `top` and `bottom` overlaps no panel
	  Space.before(...) the same going left; there x is the box's right edge
]]

local Players = game:GetService("Players")

local Space = {}

export type Box = { left: number, top: number, right: number, bottom: number }

local WIDEST = 0.6 -- anything wider than this share of the screen is a backdrop, not a panel

local function drawn(object: any): boolean
	if object.BackgroundTransparency < 0.95 then
		return true
	end
	return (object:IsA("ImageLabel") or object:IsA("ImageButton")) and object.Image ~= "" and object.ImageTransparency < 0.95
end

-- an invisible container doesn't take up room itself; what it holds does
local function collect(parent: Instance, screenWidth: number, out: { Box })
	for _, child: any in parent:GetChildren() do
		if child:IsA("GuiObject") and child.Visible then
			local at, size = child.AbsolutePosition, child.AbsoluteSize
			if drawn(child) then
				if size.X > 0 and size.Y > 0 and size.X <= screenWidth * WIDEST then
					table.insert(out, { left = at.X, top = at.Y, right = at.X + size.X, bottom = at.Y + size.Y })
				end
			else
				collect(child, screenWidth, out)
			end
		end
	end
end

function Space.panels(exclude: Instance?): { Box }
	local out = {}
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	for _, screen: any in if playerGui then playerGui:GetChildren() else {} do
		if screen ~= exclude and screen:IsA("ScreenGui") and screen.Enabled then
			collect(screen, screen.AbsoluteSize.X, out)
		end
	end
	return out
end

function Space.past(boxes: { Box }, x: number, top: number, bottom: number, width: number, gap: number): number
	local moved = true
	while moved do -- each step goes past a box for good, so this ends
		moved = false
		for _, box in boxes do
			if box.top < bottom and box.bottom > top and box.left < x + width and box.right > x then
				x = box.right + gap
				moved = true
			end
		end
	end
	return x
end

function Space.before(boxes: { Box }, x: number, top: number, bottom: number, width: number, gap: number): number
	local moved = true
	while moved do
		moved = false
		for _, box in boxes do
			if box.top < bottom and box.bottom > top and box.right > x - width and box.left < x then
				x = box.left - gap
				moved = true
			end
		end
	end
	return x
end

return Space
