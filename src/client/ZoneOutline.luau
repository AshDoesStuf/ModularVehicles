--[[
	ZoneOutline
	Draws a box round the local player's build zone while they are building.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Zones = require(Shared.Zones)

local ZoneOutline = {}

local box: SelectionBox?

function ZoneOutline.show(visible: boolean)
	if not box then
		box = Instance.new("SelectionBox")
		box.Name = "BuildZoneOutline"
		box.Color3 = Color3.fromRGB(110, 170, 255)
		box.LineThickness = 0.08
		box.Parent = workspace.CurrentCamera
	end
	local outline = box :: SelectionBox
	outline.Adornee = if visible and Config.Zones.ShowOutline then Zones.owned(Players.LocalPlayer.UserId) else nil
end

return ZoneOutline
