--[[
	DriveController
	Notices when the local player sits in a vehicle's driver seat (or is driving one by remote
	control, see RemoteControl), starts a VehicleSession for it, feeds it input every physics step,
	and tears it down when they get out.
	In a seat, throttle and steering come from the VehicleSeat, so keyboard, gamepad and mobile all
	work. By remote control there is no seat, so W / S and A / D are read from the keyboard.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local RemoteLink = require(Shared.RemoteLink)

local CameraView = require(script.Parent.CameraView)
local GroupPanel = require(script.Parent.GroupPanel)
local Groups = require(script.Parent.Groups)
local HUD = require(script.Parent.HUD)
local Hints = require(script.Parent.Hints)
local RemoteControl = require(script.Parent.RemoteControl)
local VehicleSession = require(script.Parent.VehicleSession)
local ThrottleLock = require(script.Parent.ThrottleLock)

local DriveController = {}

local player = Players.LocalPlayer
local session = nil

local JOINT_KINDS = { "hinge", "piston", "motor" }
local lastGroups: { number } = {} -- the groups the vehicle had on the last frame, ascending
local lastThrottle = 0 -- what W / S were doing on the last frame (the throttle lock needs it)

local function drivenSeat(): VehicleSeat?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat and seat:IsA("VehicleSeat") and seat.Parent and CollectionService:HasTag(seat.Parent, Config.Tags.Vehicle) then
		return seat
	end
	return nil
end

local function held(key: Enum.KeyCode): boolean
	return not UserInputService:GetFocusedTextBox() and UserInputService:IsKeyDown(key)
end

local function axis(positive: Enum.KeyCode, negative: Enum.KeyCode): number
	return (if held(positive) then 1 else 0) - (if held(negative) then 1 else 0)
end

-- One -1..1 value per hinge channel, from that channel's key pair
local function hingeInput()
	local list = {}
	for channel, pair in Config.Keys.Hinge do
		list[channel] = axis(pair[1], pair[2])
	end
	return list
end

-- The groups in use: an ascending list of numbers, and for each one how many of each joint kind it holds
local function usedGroups(ctx): ({ number }, { [number]: { [string]: number } })
	local used = {}
	for _, kind in JOINT_KINDS do
		for _, part in ctx.scan.modules[kind] do
			local channel = part:GetAttribute("Channel") or 1
			used[channel] = used[channel] or {}
			used[channel][kind] = (used[channel][kind] or 0) + 1
		end
	end
	local list = {}
	for channel in used do
		table.insert(list, channel)
	end
	table.sort(list)
	return list, used
end

-- "Hinge x2, Motor" for the panel
local function groupLabel(counts: { [string]: number }): string
	local names = {}
	for _, kind in JOINT_KINDS do
		local count = counts[kind]
		if count then
			local name = kind:gsub("^%l", string.upper)
			table.insert(names, if count > 1 then `{name} x{count}` else name)
		end
	end
	return table.concat(names, ", ")
end

local function driveHints(ctx, groups: { number }, used: { [number]: { [string]: number } })
	local keys = Config.Keys
	local modules = ctx.scan.modules
	local flies = #modules.wing + #modules.propeller + #modules.jet > 0
	local list = {}
	-- `side` puts a hint in the column at the bottom "left" or "right" instead of the middle (see Hints)
	local function add(key: any, text: string, side: string?)
		table.insert(list, { key = key, text = text, side = side })
	end

	add({ Enum.KeyCode.W, Enum.KeyCode.S }, "Throttle")
	add(keys.ThrottleLock, if ThrottleLock.isLocked() then "Unlock throttle" else "Lock throttle")
	add({ Enum.KeyCode.A, Enum.KeyCode.D }, if flies and ctx.groundedWheels == 0 then "Roll" else "Steer")
	if flies then
		add({ keys.NoseUp, keys.NoseDown }, "Pitch")
		add({ keys.YawLeft, keys.YawRight }, "Yaw")
	end
	if #modules.turbo > 0 then
		add(keys.Boost, "Boost")
	end
	if #modules.handbrake > 0 then
		add(keys.Handbrake, "Handbrake")
	end
	if #groups > 0 then
		add(keys.GroupMode, if Groups.isOn() then "Group mode: on" else "Group mode: off", "left")
	end
	if Groups.isOn() and #groups > 0 then
		-- group mode: one group at a time, moved with the first pair
		add({ keys.GroupPrev, keys.GroupNext }, "Select group", "left")
		add(keys.Hinge[1], `Move group {Groups.selected()}`, "left")
	else
		-- one hint per key pair that something on the vehicle listens to, named after what it moves
		for channel, pair in keys.Hinge do
			local counts = used[channel]
			if counts then
				local names = {}
				for _, kind in JOINT_KINDS do
					if counts[kind] then
						table.insert(names, (kind:gsub("^%l", string.upper)))
					end
				end
				local label = table.concat(names, " / ")
				add(pair, (if channel == 1 then label else `{label} {channel}`), "left")
			end
		end
	end
	if ctx.vehicle:GetAttribute("RemoteBy") == player.UserId then
		add(keys.Remote, "Stop remote control", "right")
	end
	local cameraLabel = CameraView.label()
	if cameraLabel then
		add(keys.Camera, cameraLabel, "right")
	end
	add(keys.Reset, "Flip upright", "right")
	add(keys.Build, "Build mode", "right")
	return list
end

local function stopSession()
	if session then
		session:destroy()
		session = nil
	end
	RemoteControl.detach()
	CameraView.reset()
	ThrottleLock.reset()
	GroupPanel.hide()
	HUD.hide()
	Hints.clear("drive")
end

-- Remote control only goes on while the player is alive, the vehicle still carries an RC Receiver and
-- it is within that receiver's range. `scan` is the session's last scan (nil on the first frame,
-- before there is one: the receiver was checked by the server when the link started).
local function remoteLinkHolds(vehicle: Model, scan): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not vehicle.PrimaryPart then
		return false
	end
	if not scan then
		return true
	end
	local range = RemoteLink.rangeOf(scan)
	if range == nil then
		return false
	end
	return RemoteLink.inRange(range, (root.Position - vehicle.PrimaryPart.Position).Magnitude)
end

local function onStep(dt: number)
	local seat = drivenSeat()
	local remote = if seat then nil else RemoteControl.vehicle()
	local vehicle = if seat then seat.Parent else remote
	if not vehicle then
		stopSession()
		return
	end
	local scan = if session and session.vehicle == remote then session.scan else nil
	if remote and not remoteLinkHolds(remote, scan) then
		RemoteControl.stop() -- the server clears the link; until then RemoteControl.vehicle() says nothing
		stopSession()
		return
	end
	if not session or session.vehicle ~= vehicle then
		stopSession()
		session = VehicleSession.new(vehicle, seat, player.Character)
		if remote then
			RemoteControl.attach(remote)
		end
	end

	-- a seat reports its own throttle and steering (keyboard, gamepad, touch); without one, read the keys
	local rawThrottle = if seat then seat.ThrottleFloat else axis(Enum.KeyCode.W, Enum.KeyCode.S)
	local rawSteer = if seat then seat.SteerFloat else axis(Enum.KeyCode.D, Enum.KeyCode.A)
	lastThrottle = rawThrottle

	local keys = Config.Keys
	local ctx = session:step(dt, {
		throttle = ThrottleLock.apply(rawThrottle),
		rawThrottle = rawThrottle, -- what W / S are doing right now, for the propeller throttle level
		steer = rawSteer,
		pitch = axis(keys.NoseUp, keys.NoseDown),
		yaw = axis(keys.YawRight, keys.YawLeft),
		boost = held(keys.Boost),
		handbrake = held(keys.Handbrake),
		hinge = Groups.apply(hingeInput()),
	})

	local groups, used = usedGroups(ctx)
	lastGroups = groups
	Groups.clamp(groups)
	local entries = {}
	for _, channel in groups do
		table.insert(entries, {
			channel = channel,
			label = groupLabel(used[channel]),
			keys = GroupPanel.keysText(keys.Hinge[channel]),
		})
	end
	GroupPanel.update(entries, Groups.isOn(), Groups.selected())

	CameraView.update(vehicle, ctx.scan.modules.camera)

	HUD.update(ctx)
	Hints.set("drive", driveHints(ctx, groups, used))
end

function DriveController.init()
	GroupPanel.init({
		onToggle = Groups.toggle,
		onSelect = function(channel: number)
			Groups.select(channel)
			Groups.setOn(true)
		end,
	})
	RemoteControl.init()
	RunService.Heartbeat:Connect(onStep)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not session then
			return
		end
		local keys = Config.Keys
		if input.KeyCode == keys.ThrottleLock then
			ThrottleLock.toggle(lastThrottle)
		elseif input.KeyCode == keys.Camera then
			CameraView.cycle()
		elseif input.KeyCode == keys.GroupMode then
			Groups.toggle()
		elseif input.KeyCode == keys.GroupPrev then
			Groups.step(lastGroups, -1)
		elseif input.KeyCode == keys.GroupNext then
			Groups.step(lastGroups, 1)
		end
	end)
end

return DriveController