--[[
	Rams
	Hydraulic rams: a RodConstraint (ball-jointed at both ends) from each Ram to its Ram Mount: the one
	placed with it by two clicks, else one with the same Link number. Put the ram on the frame and the mount on a part carried by a Pivot, and lengthening the rod
	swings that part, like a dump truck bed. The rods only exist outside build mode, made while every joint is
	at rest. The driver's client changes their length (client/Behaviors/Ram).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Links = require(Shared.Links)
local Remotes = require(Shared.Remotes)

local VehicleWatch = require(script.Parent.VehicleWatch)

local Rams = {}

local function partsOf(vehicle: Instance, kind: string): { BasePart }
	local list = {}
	for _, child in vehicle:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("Kind") == kind then
			table.insert(list, child)
		end
	end
	return list
end

local function clear(vehicle: Model)
	for _, ram in partsOf(vehicle, "ram") do
		for _, name in { "Ram", "RamStart" } do
			local old = ram:FindFirstChild(name)
			if old then
				old:Destroy()
			end
		end
	end
	for _, mount in partsOf(vehicle, "rammount") do
		local old = mount:FindFirstChild("RamEnd")
		if old then
			old:Destroy()
		end
	end
end

local function build(vehicle: Model)
	clear(vehicle)
	local owner = Players:GetPlayerByUserId(vehicle:GetAttribute("OwnerId") or 0)
	local mounts = partsOf(vehicle, "rammount")
	-- rams placed with two clicks have their own mount; the rest share mounts by Link number
	local paired = {}
	for _, pair in Links.pairs(vehicle, "ram", "rammount") do
		paired[pair[1]] = pair[2]
	end
	for _, ram in partsOf(vehicle, "ram") do
		local link = ram:GetAttribute("Link") or 1
		local mount = paired[ram]
		if not ram:GetAttribute("Pair") then
			for _, candidate in mounts do
				if not candidate:GetAttribute("Pair") and (candidate:GetAttribute("Link") or 1) == link then
					mount = candidate
					break
				end
			end
		end
		if not mount then
			if owner then
				local what = if ram:GetAttribute("Pair") then "lost its mount" else `on link {link} has no Ram Mount`
				Remotes.Notify:FireClient(owner, `A Ram {what}`)
			end
			continue
		end
		local start = Instance.new("Attachment")
		start.Name = "RamStart"
		start.Parent = ram
		local finish = mount:FindFirstChild("RamEnd") or Instance.new("Attachment")
		finish.Name = "RamEnd"
		finish.Parent = mount

		local length = (ram.Position - mount.Position).Magnitude
		local rod = Instance.new("RodConstraint")
		rod.Name = "Ram"
		rod.Attachment0 = start
		rod.Attachment1 = finish
		rod.Length = length
		rod:SetAttribute("Rest", length)
		rod.Visible = true
		rod.Thickness = 0.35
		rod.Color = BrickColor.new("Medium stone grey")
		rod.Parent = ram

		-- a ram or mount that is blown off or released lets go
		local function detached()
			if ram.Parent ~= vehicle or mount.Parent ~= vehicle then
				rod:Destroy()
			end
		end
		ram.AncestryChanged:Connect(detached)
		mount.AncestryChanged:Connect(detached)
	end
end

function Rams.init()
	VehicleWatch.run(build, clear)
end

return Rams
