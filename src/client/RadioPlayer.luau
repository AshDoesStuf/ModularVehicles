--[[
	RadioPlayer
	The Radio module. Every client plays every vehicle's radio from its RadioId and RadioState
	("playing" / "paused" / "stopped") attributes. The owner gets a Radio button under Garage and
	Settings while their vehicle with a radio is running, to type an audio ID and control it.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local Modal = require(script.Parent.Modal)
local Panels = require(script.Parent.Panels)

local RadioPlayer = {}

local BACKGROUND = Color3.fromRGB(24, 26, 33)
local BUTTON = Color3.fromRGB(48, 52, 64)

local player = Players.LocalPlayer

local function radioOf(vehicle: Model): BasePart?
	for _, part in vehicle:GetChildren() do
		if part:GetAttribute("Kind") == "radio" and part:IsA("BasePart") then
			return part -- only the first radio plays, so two don't echo each other
		end
	end
	return nil
end

local function update(vehicle: Model, part: BasePart)
	local sound = part:FindFirstChild("RadioSound") :: Sound?
	if not sound then
		local new = Instance.new("Sound")
		new.Name = "RadioSound"
		new.Looped = true
		new.RollOffMinDistance = 10
		new.RollOffMaxDistance = 120
		new.Parent = part
		sound = new
	end
	local radio = sound :: Sound
	radio.Volume = part:GetAttribute("Volume") or 0.5
	local id = vehicle:GetAttribute("RadioId")
	local asset = if id then `rbxassetid://{id}` else ""
	if radio.SoundId ~= asset then
		radio:Stop()
		radio.SoundId = asset
	end
	local state = if id then vehicle:GetAttribute("RadioState") else nil
	if state == "playing" then
		if radio.IsPaused then
			radio:Resume()
		elseif not radio.IsPlaying then
			radio:Play()
		end
	elseif state == "paused" then
		if radio.IsPlaying then
			radio:Pause()
		end
	else
		radio:Stop()
	end
end

-- The player's own running vehicle with a radio: the one they sit in, or one left running
local function ownVehicle(): (Model?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		if vehicle:GetAttribute("OwnerId") ~= player.UserId or vehicle:GetAttribute("Building") then
			continue
		end
		if (seat and seat:IsDescendantOf(vehicle)) or vehicle:GetAttribute("KeepRunning") then
			local part = radioOf(vehicle)
			if part then
				return vehicle, part
			end
		end
	end
	return nil, nil
end

local function make(class: string, parent: Instance, properties: { [string]: any }): any
	local object = Instance.new(class)
	for name, value in properties do
		(object :: any)[name] = value
	end
	object.Parent = parent
	return object
end

local function button(parent: Instance, text: string, onClick: () -> ()): TextButton
	local new = make("TextButton", parent, {
		BackgroundColor3 = BUTTON,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1),
		Text = text,
	})
	make("UICorner", new, { CornerRadius = UDim.new(0, 6) })
	new.Activated:Connect(onClick)
	return new
end

function RadioPlayer.init()
	local gui = make("ScreenGui", player:WaitForChild("PlayerGui"), {
		Name = "VehicleRadio",
		ResetOnSpawn = false,
		DisplayOrder = 11,
	})

	local panel: ScrollingFrame
	local openButton = button(gui, "Radio", function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			Panels.opened("radio")
		end
	end)
	openButton.BackgroundColor3 = BACKGROUND
	openButton.Size = UDim2.fromOffset(110, 28)
	openButton.Position = UDim2.new(1, -122, 0, 80) -- below Garage and Settings
	openButton.Visible = false

	panel = make("ScrollingFrame", gui, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 116),
		Size = UDim2.fromOffset(300, 180),
		BackgroundColor3 = BACKGROUND,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Visible = false,
	})
	local function close()
		panel.Visible = false
	end
	Panels.register("radio", close)
	local body = Modal.wrap(panel, "Radio", close)

	make("UIListLayout", body, { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })
	local box = make("TextBox", body, {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundColor3 = BUTTON,
		BorderSizePixel = 0,
		Font = Enum.Font.Gotham,
		TextSize = 14,
		TextColor3 = Color3.new(1, 1, 1),
		PlaceholderText = "Paste an audio ID",
		Text = "",
		ClearTextOnFocus = false,
	})
	local row = make("Frame", body, { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1 })
	make("UIListLayout", row, {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	local status = make("TextLabel", body, {
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1),
		TextWrapped = true,
		Text = "",
	})

	local function send(state: string)
		local vehicle = ownVehicle()
		if not vehicle then
			return
		end
		-- takes a bare number, rbxassetid://number, or a Creator Store link
		local id = box.Text:match("%d+") or vehicle:GetAttribute("RadioId")
		if id then
			Remotes.SetRadio:FireServer(vehicle, id, state)
		else
			status.Text = "Enter an audio ID first"
		end
	end
	for order, entry in { { "Play", "playing" }, { "Pause", "paused" }, { "Stop", "stopped" } } do
		local control = button(row, entry[1], function()
			send(entry[2])
		end)
		control.LayoutOrder = order
		control.Size = UDim2.new(1 / 3, -4, 1, 0)
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Config.Keys.Radio then
			local vehicle = ownVehicle()
			if vehicle then
				send(if vehicle:GetAttribute("RadioState") == "playing" then "stopped" else "playing")
			end
		end
	end)

	RunService.Heartbeat:Connect(function()
		for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
			local part = radioOf(vehicle)
			if part then
				update(vehicle, part)
			end
		end

		local vehicle, part = ownVehicle()
		openButton.Visible = vehicle ~= nil
		if not vehicle or not part then
			panel.Visible = false
		elseif panel.Visible then
			local sound = part:FindFirstChild("RadioSound") :: Sound?
			local state = vehicle:GetAttribute("RadioState")
			status.Text = if state == "playing" and sound and not sound.IsLoaded
				then "Loading... if it stays silent, this game may not be allowed to play that audio"
				else `{state or "stopped"}: {vehicle:GetAttribute("RadioId") or "no track"}`
		end
	end)
end

return RadioPlayer
