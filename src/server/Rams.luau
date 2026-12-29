--[[
	Rams
	Hydraulic rams: a RodConstraint (ball-jointed at both ends) from each Ram to the Ram Mount with the same
	Link number. Put the ram on the frame and the mount on a part carried by a Pivot, and lengthening the rod
	swings that part, like a dump truck bed. The rods only exist outside build mode, made while every joint is
	at rest. The driver's client changes their length (client/Behaviors/Ram).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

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

local function clear(vehicle: Instance)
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
	if vehicle:GetAttribute("Building") then
		return
	end
	clear(vehicle)
	local owner = Players:GetPlayerByUserId(vehicle:GetAttribute("OwnerId") or 0)
	local mounts = partsOf(vehicle, "rammount")
	for _, ram in partsOf(vehicle, "ram") do
		local link = ram:GetAttribute("Link") or 1
		local mount
		for _, candidate in mounts do
			if (candidate:GetAttribute("Link") or 1) == link then
				mount = candidate
				break
			end
		end
		if not mount then
			if owner then
				Remotes.Notify:FireClient(owner, `A Ram on link {link} has no Ram Mount`)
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
	local function watch(vehicle: Instance)
		if not vehicle:IsA("Model") then
			return
		end
		vehicle:GetAttributeChangedSignal("Building"):Connect(function()
			if vehicle:GetAttribute("Building") then
				clear(vehicle)
			else
				task.defer(build, vehicle) -- after the joints have been let go
			end
		end)
		task.defer(build, vehicle)
	end
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		watch(vehicle)
	end
	CollectionService:GetInstanceAddedSignal(Config.Tags.Vehicle):Connect(watch)
end

return Rams
