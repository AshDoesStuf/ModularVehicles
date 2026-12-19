--[[
	BuildController
	Build mode on the client: finds the player's vehicle, shows the palette, previews placements
	with ghosts, and sends clicks to the server. The server re-validates everything, so this is
	only about feedback.

	  B   toggle build mode (or just the palette when no vehicle exists yet)
	  F   get in and drive
	  Y   flip the vehicle upright
	  Q / E   rotate the vehicle while building,  R / T   raise / lower it
	  Move tool: click the ground to put the vehicle there
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Placement = require(Shared.Placement)
local Remotes = require(Shared.Remotes)

local BuildUI = require(script.Parent.BuildUI)
local Ghost = require(script.Parent.Ghost)
local Markers = require(script.Parent.Markers)

local BuildController = {}

local NOTICE_SECONDS = 3

local player = Players.LocalPlayer
local ui
local panelOpen = true
local mirror = true
local tool = { kind = "item", id = "wheel" }
local noticeUntil = 0

local function parseTool(key: string)
	local kind, value = string.match(key, "^(%w+):?(.*)$")
	if kind == "item" then
		return { kind = "item", id = value }
	elseif kind == "flag" then
		return { kind = "flag", flag = value }
	elseif kind == "move" then
		return { kind = "move" }
	end
	return { kind = "remove" }
end

local function myVehicle(): Model?
	for _, model in CollectionService:GetTagged(Config.Tags.Vehicle) do
		if model:GetAttribute("OwnerId") == player.UserId and model.PrimaryPart then
			return model
		end
	end
	return nil
end

local function aim(vehicle: Model): RaycastResult?
	local camera = workspace.CurrentCamera
	local location = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(location.X, location.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { vehicle }
	return workspace:Raycast(ray.Origin, ray.Direction * 500, params)
end

-- Where the cursor points in the world, ignoring the vehicle and the player (for the Move tool)
local function aimAtWorld(vehicle: Model): RaycastResult?
	local location = UserInputService:GetMouseLocation()
	local ray = workspace.CurrentCamera:ViewportPointToRay(location.X, location.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { vehicle, player.Character }
	return workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
end

local function setStatus(text: string)
	if os.clock() >= noticeUntil then
		ui:setStatus(text)
	end
end

-- Ghost preview for the item under the cursor (and its mirror twin)
local function updateGhosts(vehicle: Model)
	if tool.kind == "move" then
		Ghost.hideFrom(1)
		setStatus("Click the ground to move your vehicle there")
		return
	end

	local hit = aim(vehicle)
	if tool.kind ~= "item" or not hit then
		Ghost.hideFrom(1)
		setStatus(if tool.kind == "item" then "Aim at your vehicle" else "Click a part")
		return
	end

	local result = Placement.resolve(vehicle, tool.id, hit.Instance, hit.Position, hit.Normal)
	if not result.valid then
		Ghost.hideFrom(1)
		setStatus(result.reason)
		return
	end
	Ghost.show(1, tool.id, result.cframe, true)
	setStatus("Click to place")

	local twinPart, twinPos, twinNormal
	if mirror and Catalog.Items[tool.id].Mirrorable then
		twinPart, twinPos, twinNormal = Placement.mirrorHit(vehicle, hit.Position, hit.Normal)
	end
	local twin = twinPart and Placement.resolve(vehicle, tool.id, twinPart, twinPos, twinNormal)
	if twin and twin.valid then
		Ghost.show(2, tool.id, twin.cframe, true)
	else
		Ghost.hideFrom(2)
	end
end

local function onFrame()
	local vehicle = myVehicle()
	local building = vehicle ~= nil and vehicle:GetAttribute("Building") == true

	ui:setVisible(building or (vehicle == nil and panelOpen))
	ui:setDrivetrain(vehicle and vehicle:GetAttribute("Drivetrain"))
	Markers.sync(vehicle, building)

	if building then
		updateGhosts(vehicle)
	else
		Ghost.hideFrom(1)
	end
end

local function onClick()
	local vehicle = myVehicle()
	if not vehicle or vehicle:GetAttribute("Building") ~= true then
		return
	end

	if tool.kind == "move" then
		local ground = aimAtWorld(vehicle)
		if ground then
			Remotes.TransformVehicle:FireServer("to", ground.Position)
		end
		return
	end

	local hit = aim(vehicle)
	if not hit then
		return
	end

	if tool.kind == "item" then
		Remotes.Place:FireServer(tool.id, hit.Instance, hit.Position, hit.Normal, mirror)
	elseif tool.kind == "remove" then
		Remotes.Remove:FireServer(hit.Instance)
	elseif tool.kind == "flag" and hit.Instance:GetAttribute("Kind") == "wheel" then
		Remotes.ToggleFlag:FireServer(hit.Instance, tool.flag)
	end
end

-- sign is +1 / -1; the step size comes from Config.Move
local function sendTransform(kind: string, sign: number)
	local step = if kind == "rotate" then Config.Move.RotateStep else Config.Move.LiftStep
	Remotes.TransformVehicle:FireServer(kind, sign * step)
end

local function onKey(keyCode: Enum.KeyCode)
	local vehicle = myVehicle()
	local keys = Config.Keys
	if keyCode == keys.Build then
		if vehicle then
			Remotes.SetBuilding:FireServer(vehicle:GetAttribute("Building") ~= true)
		else
			panelOpen = not panelOpen
		end
	elseif keyCode == keys.Enter and vehicle then
		Remotes.EnterVehicle:FireServer()
	elseif keyCode == keys.Reset and vehicle then
		Remotes.ResetVehicle:FireServer()
	elseif vehicle and vehicle:GetAttribute("Building") == true then
		-- build mode only: nudge the anchored vehicle around
		if keyCode == keys.RotateLeft then
			sendTransform("rotate", 1)
		elseif keyCode == keys.RotateRight then
			sendTransform("rotate", -1)
		elseif keyCode == keys.Raise then
			sendTransform("lift", 1)
		elseif keyCode == keys.Lower then
			sendTransform("lift", -1)
		end
	end
end

function BuildController.init()
	ui = BuildUI.new({
		onSpawn = function(bodyId)
			Remotes.SpawnBody:FireServer(bodyId)
		end,
		onTool = function(key)
			tool = parseTool(key)
			ui:setSelected(key)
		end,
		onMirror = function(enabled)
			mirror = enabled
		end,
		onDrivetrain = function(mode)
			Remotes.SetDrivetrain:FireServer(mode)
		end,
		onTransform = sendTransform,
		onDrive = function()
			Remotes.EnterVehicle:FireServer()
		end,
		onDestroy = function()
			Remotes.DestroyVehicle:FireServer()
		end,
	})
	ui:setSelected("item:wheel")
	ui:setMirror(mirror)

	Remotes.Notify.OnClientEvent:Connect(function(text)
		noticeUntil = os.clock() + NOTICE_SECONDS
		ui:setStatus(tostring(text), true)
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			onClick()
		elseif input.UserInputType == Enum.UserInputType.Keyboard then
			onKey(input.KeyCode)
		end
	end)

	RunService.RenderStepped:Connect(onFrame)
end

return BuildController
