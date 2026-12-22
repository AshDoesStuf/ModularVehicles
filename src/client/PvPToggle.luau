--[[
	PvPToggle
	The on-screen PvP button, and a marker over the vehicles of players who have PvP on.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local PvPToggle = {}

local player = Players.LocalPlayer

local function updateMarker(vehicle: Model)
	local body = vehicle.PrimaryPart
	if not body then
		return
	end
	local owner = Players:GetPlayerByUserId(vehicle:GetAttribute("OwnerId") or 0)
	local marker = body:FindFirstChild("PvPMarker")
	if not (owner and owner:GetAttribute("PvP")) then
		if marker then
			marker:Destroy()
		end
	elseif not marker then
		local gui = Instance.new("BillboardGui")
		gui.Name = "PvPMarker"
		gui.Size = UDim2.fromOffset(60, 24)
		gui.StudsOffsetWorldSpace = Vector3.new(0, 8, 0)
		gui.AlwaysOnTop = true
		gui.MaxDistance = 250
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = "PvP"
		label.TextColor3 = Color3.fromRGB(255, 80, 70)
		label.TextStrokeTransparency = 0
		label.Font = Enum.Font.GothamBold
		label.TextSize = 18
		label.Parent = gui
		gui.Parent = body
	end
end

function PvPToggle.init()
	local screen = Instance.new("ScreenGui")
	screen.Name = "PvPToggle"
	screen.ResetOnSpawn = false

	local button = Instance.new("TextButton")
	button.AnchorPoint = Vector2.new(0.5, 0)
	button.Position = UDim2.new(0.5, 0, 0, 8)
	button.Size = UDim2.fromOffset(110, 32)
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 16
	button.Parent = screen
	Instance.new("UICorner").Parent = button
	screen.Parent = player:WaitForChild("PlayerGui")

	local function refresh()
		local on = player:GetAttribute("PvP") == true
		button.Text = if on then "PvP: ON" else "PvP: OFF"
		button.BackgroundColor3 = if on then Color3.fromRGB(190, 60, 55) else Color3.fromRGB(60, 64, 72)
	end
	player:GetAttributeChangedSignal("PvP"):Connect(refresh)
	refresh()

	button.Activated:Connect(function()
		Remotes.SetPvP:FireServer(player:GetAttribute("PvP") ~= true)
	end)

	RunService.Heartbeat:Connect(function()
		for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
			updateMarker(vehicle)
		end
	end)
end

return PvPToggle
