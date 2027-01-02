--[[
	DriveController
	Notices when the local player sits in a vehicle's driver seat (or is driving one by remote
	control, see RemoteControl), starts a VehicleSession for it, feeds it input every physics step,
	and tears it down when they get out.
	Unless the vehicle is set to keep running (Config.Keys.KeepRunning, server/KeepRunning): then the
	session carries on after you leave, with neutral controls (a locked throttle stays locked), until
	you switch it off, enter another vehicle, or the vehicle goes into build mode.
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
local Crew = require(Shared.Crew)
local RemoteLink = require(Shared.RemoteLink)
local Towline = require(Shared.Towline)
local Remotes = require(Shared.Remotes)

local DriverKeys = require(script.Parent.DriverKeys)
local CameraView = require(script.Parent.CameraView)
local ComputerPanel = require(script.Parent.ComputerPanel)
local CrewLink = require(script.Parent.CrewLink)
local GroupPanel = require(script.Parent.GroupPanel)
local Groups = require(script.Parent.Groups)
local HUD = require(script.Parent.HUD)
local Hints = require(script.Parent.Hints)
local RemoteControl = require(script.Parent.RemoteControl)
local VehicleSession = require(script.Parent.VehicleSession)
local ThrottleLock = require(script.Parent.ThrottleLock)
local Towing = require(script.Parent.Towing)
local TrailerControl = require(script.Parent.TrailerControl)
local Thruster = require(script.Parent.Behaviors.Thruster)
local VehicleEffects = require(script.Parent.VehicleEffects)
local DamageVisuals = require(script.Parent.DamageVisuals)
local Keybinds = require(script.Parent.Keybinds)

local DriveController = {}

local player = Players.LocalPlayer
local session = nil

local JOINT_KINDS = { "hinge", "piston", "motor", "ram" }
local lastGroups: { number } = {} -- the groups the vehicle had on the last frame, ascending
local lastThrottle = 0 -- what W / S were doing on the last frame (the throttle lock needs it)
local idle = false -- the session is for a vehicle that is kept running, with nobody driving it

local function drivenSeat(): VehicleSeat?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat and seat:IsA("VehicleSeat") and seat.Parent and CollectionService:HasTag(seat.Parent, Config.Tags.Vehicle) then
		return seat
	end
	return nil
end

local function isKept(vehicle: Model): boolean
	return vehicle.Parent ~= nil
		and vehicle.PrimaryPart ~= nil
		and vehicle:GetAttribute("OwnerId") == player.UserId
		and vehicle:GetAttribute("KeepRunning") == true
		and not vehicle:GetAttribute("Building")
end

-- The vehicle that is being kept running while nobody drives it: the one already being simulated, else any
local function keptVehicle(): Model?
	if session and isKept(session.vehicle) then
		return session.vehicle
	end
	for _, model in CollectionService:GetTagged(Config.Tags.Vehicle) do
		if isKept(model) then
			return model
		end
	end
	return nil
end

local function held(key: Enum.KeyCode): boolean
	return not Keybinds.capturing
		and not UserInputService:GetFocusedTextBox()
		and UserInputService:IsKeyDown(key)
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

-- Which thruster keys are held, by slot (see Config.Thruster)
local function thrusterInput()
	local list = {}
	for slot, key in Config.Thruster.Keys do
		list[slot] = held(key)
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

local airborne = false

local function driveHints(ctx, groups: { number }, used: { [number]: { [string]: number } }, crew, towed, canSwitch: boolean?)
	local keys = Config.Keys
	local modules = ctx.scan.modules
	local flies = #modules.wing + #modules.propeller + #modules.jet > 0
	local list = {}
	-- `side` puts a hint in the column at the bottom "left" or "right" instead of the middle (see Hints)
	local function add(key: any, text: string, side: string?)
		table.insert(list, { key = key, text = text, side = side })
	end

	local bound = DriverKeys.read(ctx.vehicle, flies and ctx.groundedWheels == 0)
	add({ bound.forward[1], bound.back[1] }, "Throttle")
	add(keys.ThrottleLock, if ThrottleLock.isLocked() then "Unlock throttle" else "Lock throttle")
	add({ bound.left[1], bound.right[1] }, if flies and ctx.groundedWheels == 0 then "Roll" else "Steer")
	if flies then
		add({ bound.noseUp[1], bound.noseDown[1] }, "Pitch")
		add({ bound.yawLeft[1], bound.yawRight[1] }, "Yaw")
	end
	if #modules.turbo > 0 then
		add(keys.Boost, "Boost")
	end
	if #modules.handbrake > 0 then
		add(keys.Handbrake, "Handbrake")
	end
	if #modules.computer > 0 then
		add(keys.Computer, "Pause / resume computer", "right")
	end

	if #modules.thruster > 0 and not crew.thrusters then
		local bySlot = {}
		for _, thruster in modules.thruster do
			local slot = thruster:GetAttribute("Control") or 1
			bySlot[slot] = bySlot[slot] or {}
			table.insert(bySlot[slot], thruster)
		end
		for slot, key in Config.Thruster.Keys do
			local parts = bySlot[slot]
			if parts then
				local direction = Thruster.describe(ctx.cf, parts)
				add(key, if direction then `Thrust {direction}` else `Thrusters {slot}`)
			end
		end
	end

	local bolts = {}
	for _, bolt in (towed or modules).bolt do
		bolts[bolt:GetAttribute("Control") or 1] = true
	end
	local boltsTaken = #Crew.sitters(ctx.vehicle, Crew.BOLTS) > 0
	for slot, key in keys.Release do
		if bolts[slot] and not boltsTaken then
			add(key, `Release {slot}`)
		end
	end
	local cannons = {}
	for _, cannon in (towed or modules).cannon do
		cannons[cannon:GetAttribute("FireKey") or 1] = true
	end
	for _, kind in { "saw", "flamethrower" } do
		for _, weapon in (towed or modules)[kind] do
			if weapon:GetAttribute("Activation") ~= 3 then
				cannons[weapon:GetAttribute("FireKey") or 1] = true
			end
		end
	end
	local weaponsTaken = #Crew.sitters(ctx.vehicle, Crew.WEAPONS) > 0
	for slot, key in keys.Fire do
		if cannons[slot] and not weaponsTaken then
			add(key, `Fire {slot}`)
		end
	end
	if #modules.hitch > 0 and not crew.hitch then
		local coupled = false
		for _, hitch in modules.hitch do
			if hitch:GetAttribute("Coupled") then
				coupled = true
			end
		end
		add(keys.Hitch, if coupled then "Release hitch" else "Couple hitch")
	end
	local loaders = (towed or modules).loader
	if #loaders > 0 then
		local holding = false
		for _, loader in loaders do
			if loader.Parent and loader.Parent:GetAttribute("Holding") then
				holding = true
			end
		end
		add(keys.Loader, if holding then "Release vehicle" else "Load vehicle")
	end
	if canSwitch then
		add(keys.SwitchControl, if towed then "Controlling: trailer" else "Controlling: vehicle", "left")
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
	add(keys.KeepRunning, if ctx.vehicle:GetAttribute("KeepRunning") then "Keep running: on" else "Keep running: off", "right")
	add(keys.Reset, "Flip upright", "right")
	add(keys.Build, "Build mode", "right")
	return list
end

local function stopSession()
	idle = false
	if session then
		session:destroy()
		session = nil
	end
	Towing.clear()
	TrailerControl.active = false
	RemoteControl.detach()
	CameraView.reset("drive")
	ThrottleLock.reset()
	GroupPanel.hide()
	ComputerPanel.hide()
	HUD.hide()
	Hints.clear("drive")
	VehicleEffects.clear()
	DamageVisuals.clear()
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
	local kept = false
	if not vehicle then
		-- nobody driving: sitting in your own co-op seat, or a vehicle set to keep running
		vehicle = CrewLink.ownVehicle() or keptVehicle()
		kept = vehicle ~= nil
	end
	if not vehicle then
		stopSession()
		return
	end
	local scan = if session and session.vehicle == remote then session.scan else nil
	if remote and not remoteLinkHolds(remote, scan) then
		RemoteControl.stop() -- the server clears the link; until then RemoteControl.vehicle() says nothing
		remote = nil
		vehicle = keptVehicle()
		kept = vehicle ~= nil
		if not vehicle then
			stopSession()
			return
		end
	end
	if not session or session.vehicle ~= vehicle then
		-- only the vehicle you drove last keeps running: switching to another one lets the old one go
		if session and isKept(session.vehicle) then
			Remotes.SetKeepRunning:FireServer(session.vehicle, false)
		end
		stopSession()
		session = VehicleSession.new(vehicle, seat, player.Character)
	end
	if remote then
		RemoteControl.attach(remote) -- does nothing when already attached
	end

	if kept then
		-- nobody is driving: carry on with neutral controls (a locked throttle stays locked)
		if not idle then
			idle = true
			RemoteControl.detach()
			CameraView.reset("drive")
			GroupPanel.hide()
			ComputerPanel.hide()
			HUD.hide()
			Hints.clear("drive")
		end
		session:setCharacter(player.Character)
		local input = {
			throttle = ThrottleLock.apply(0),
			rawThrottle = 0,
			steer = 0,
			pitch = 0,
			yaw = 0,
			boost = false,
			handbrake = false,
			hinge = {},
		}
		CrewLink.apply(session.scan, input) -- co-op seats still work with nobody driving
		local keptContext = session:step(dt, input)
		Towing.step(dt, session.vehicle, player.Character, Towline.controlled(session.vehicle))
		TrailerControl.active = false
		VehicleEffects.step(keptContext)
		DamageVisuals.step(keptContext)
		return
	end
	idle = false

	-- a seat reports its own throttle and steering (keyboard, gamepad, touch); without one, read the keys
	-- (airborne is from the last frame's physics)
	local bound, custom = DriverKeys.read(vehicle :: Instance, airborne)
	local rawThrottle = DriverKeys.axis(bound.forward, bound.back)
	local rawSteer = DriverKeys.axis(bound.right, bound.left)
	-- with default keys the seat's values are used as before; with own keys only for gamepad / touch
	if seat and (not custom or (rawThrottle == 0 and rawSteer == 0 and not DriverKeys.seatKeysHeld())) then
		rawThrottle, rawSteer = seat.ThrottleFloat, seat.SteerFloat
	end
	lastThrottle = rawThrottle

	local keys = Config.Keys
	local input = {
		throttle = ThrottleLock.apply(rawThrottle),
		rawThrottle = rawThrottle, -- what W / S are doing right now, for the propeller throttle level
		steer = rawSteer,
		pitch = DriverKeys.axis(bound.noseUp, bound.noseDown),
		yaw = DriverKeys.axis(bound.yawRight, bound.yawLeft),
		boost = held(keys.Boost),
		handbrake = held(keys.Handbrake),
		hinge = Groups.apply(hingeInput()),
		thrusters = thrusterInput(),
	}
	CrewLink.apply(session.scan, input) -- co-op seats take over what they control
	local controlled = Towline.controlled(session.vehicle)
	TrailerControl.active = TrailerControl.active and #controlled > 0
	local trailerJoints = nil
	if TrailerControl.active then
		input.hinge = {} -- the joint keys belong to the trailer for now
		trailerJoints = hingeInput()
	end
	local ctx = session:step(dt, input)
	Towing.step(dt, session.vehicle, player.Character, controlled, trailerJoints)
	local modules = ctx.scan.modules
	airborne = ctx.groundedWheels == 0 and #modules.wing + #modules.propeller + #modules.jet > 0
	VehicleEffects.step(ctx)
	DamageVisuals.step(ctx)

	local groups, used = usedGroups(ctx)
	local crew = CrewLink.delegated(ctx.scan)
	if crew.joints then
		groups, used = {}, {} -- somebody else has the joints: no group panel or joint hints
	end
	local towedModules = nil
	if TrailerControl.active then
		towedModules = Towing.modules(controlled)
		local _, towedUsed = usedGroups({ scan = { modules = towedModules } })
		groups, used = {}, towedUsed
	end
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

	CameraView.update("drive", vehicle, ctx.scan.modules.camera)

	HUD.update(ctx)
	ComputerPanel.update(session.computer.report)
	Hints.set("drive", driveHints(ctx, groups, used, crew, towedModules, #controlled > 0))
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
	CrewLink.init()
	RunService.Heartbeat:Connect(onStep)
	Remotes.FlipVehicle.OnClientEvent:Connect(function(vehicle: Model?, target: CFrame)
		local body = vehicle and vehicle.PrimaryPart
		if not vehicle or not body then
			return
		end
		vehicle:PivotTo(target)
		body.AssemblyLinearVelocity = Vector3.zero
		body.AssemblyAngularVelocity = Vector3.zero
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not session then
			return
		end
		local keys = Config.Keys
		if input.KeyCode == keys.KeepRunning then
			Remotes.SetKeepRunning:FireServer(session.vehicle, session.vehicle:GetAttribute("KeepRunning") ~= true)
		elseif idle then
			return -- nobody is driving: nothing else on the keyboard is for this vehicle
		elseif input.KeyCode == keys.SwitchControl then
			TrailerControl.active = not TrailerControl.active and #Towline.controlled(session.vehicle) > 0
		elseif input.KeyCode == keys.ThrottleLock then
			ThrottleLock.toggle(lastThrottle)
		elseif input.KeyCode == keys.Computer then
			session.computer:toggle()
		elseif input.KeyCode == keys.Camera then
			CameraView.cycle()
		elseif input.KeyCode == keys.Hitch and session.scan and #session.scan.modules.hitch > 0 and not CrewLink.delegated(session.scan).hitch then
			Remotes.ToggleHitch:FireServer(session.vehicle) -- the server couples or releases (see server/Hitches)
		elseif input.KeyCode == keys.Loader then
			-- see server/Loader, which also checks that there is a Loader to work
			Remotes.ToggleLoader:FireServer(session.vehicle, TrailerControl.active)
		elseif table.find(keys.Release, input.KeyCode) then
			Remotes.Release:FireServer(session.vehicle, table.find(keys.Release, input.KeyCode), TrailerControl.active)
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