--[[
	Keybinds
	The player's own thruster keys. They start as the numpad keys in Config.Thruster.Keys and can be
	changed in the Settings menu (see KeybindsSection). The server keeps them between sessions (see
	server/KeybindStore).

	A change is written straight into this client's copy of Config.Thruster.Keys and KeyNames, so the
	driving code, the control hints and the Properties panel all follow without knowing about this
	module. The server and other players keep their own copies.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local Keybinds = {}

local keys = Config.Thruster.Keys
local names = Config.Thruster.KeyNames
local defaultKeys = table.clone(keys)
local defaultNames = table.clone(names)

-- How many slots a thruster can actually be set to (the same limit as in Properties)
Keybinds.Count = math.min(#keys, Config.Channels.Count)

Keybinds.revision = 0 -- goes up on every change, so a menu knows when to redraw
Keybinds.capturing = nil :: number? -- the slot waiting for a key press, if any

-- Keys that can't be bound: the seat uses them to drive and to get out
local RESERVED = {
	[Enum.KeyCode.W] = true,
	[Enum.KeyCode.A] = true,
	[Enum.KeyCode.S] = true,
	[Enum.KeyCode.D] = true,
	[Enum.KeyCode.Up] = true,
	[Enum.KeyCode.Down] = true,
	[Enum.KeyCode.Left] = true,
	[Enum.KeyCode.Right] = true,
	[Enum.KeyCode.Space] = true,
}

-- The other controls that are live while driving, as { Config.Keys entry, what to call it }
local DRIVING = {
	{ "Enter", "enter vehicle" },
	{ "Reset", "flip upright" },
	{ "Garage", "Garage" },
	{ "Settings", "Settings" },
	{ "Remote", "remote control" },
	{ "Camera", "camera" },
	{ "Boost", "boost" },
	{ "Handbrake", "handbrake" },
	{ "Hitch", "hitch" },
	{ "KeepRunning", "keep running" },
	{ "ThrottleLock", "throttle lock" },
	{ "NoseUp", "pitch" },
	{ "NoseDown", "pitch" },
	{ "YawLeft", "yaw" },
	{ "YawRight", "yaw" },
	{ "GroupMode", "group mode" },
	{ "GroupPrev", "select group" },
	{ "GroupNext", "select group" },
}

local function changed()
	Keybinds.revision += 1
end

local touched = false -- the player changed a key this session, so a late answer must not undo it

local function save()
	touched = true
	local list = {}
	for slot, key in keys do
		list[slot] = key.Name
	end
	Remotes.SaveKeybinds:FireServer(list)
end

local function nameOf(key: Enum.KeyCode): string
	local pad = key.Name:match("^Keypad(.+)$")
	if pad then
		local slot = table.find(defaultKeys, key)
		return if slot then defaultNames[slot] else `Num {pad}`
	end
	local text = UserInputService:GetStringForKeyCode(key)
	return if text:match("%S") then text:upper() else key.Name
end

function Keybinds.name(slot: number): string
	return names[slot]
end

-- What else this key does while driving, or nil
function Keybinds.conflict(key: Enum.KeyCode): string?
	local found = {}
	for _, entry in DRIVING do
		if Config.Keys[entry[1]] == key and not table.find(found, entry[2]) then
			table.insert(found, entry[2])
		end
	end
	for group, pair in Config.Keys.Hinge do
		if table.find(pair, key) then
			table.insert(found, `joint group {group}`)
		end
	end
	return if #found > 0 then table.concat(found, ", ") else nil
end

function Keybinds.conflictOf(slot: number): string?
	return Keybinds.conflict(keys[slot])
end

-- Binds `key` to `slot`. A slot that already had that key gets this slot's old one, so two slots
-- never share a key. False if the key can't be used.
function Keybinds.set(slot: number, key: Enum.KeyCode): boolean
	if key == Enum.KeyCode.Unknown or RESERVED[key] then
		return false
	end
	local other = table.find(keys, key)
	if other and other ~= slot then
		keys[other], names[other] = keys[slot], names[slot]
	end
	keys[slot], names[slot] = key, nameOf(key)
	changed()
	save()
	return true
end

function Keybinds.reset()
	for slot, key in defaultKeys do
		keys[slot], names[slot] = key, defaultNames[slot]
	end
	changed()
	save()
end

-- Puts saved keys in place. All or nothing: a list with an unknown, reserved or repeated key is
-- ignored, so the defaults stay.
local function apply(saved: { string })
	local loaded = {}
	for slot = 1, #keys do
		-- looking up a name that isn't a KeyCode throws
		local found, key = pcall(function()
			return (Enum.KeyCode :: any)[saved[slot]]
		end)
		if not found or not key or key == Enum.KeyCode.Unknown or RESERVED[key] or table.find(loaded, key) then
			return
		end
		loaded[slot] = key
	end
	for slot, key in loaded do
		keys[slot], names[slot] = key, nameOf(key)
	end
	changed()
end

-- Asks the server for the saved keys
function Keybinds.init()
	Remotes.KeybindsLoaded.OnClientEvent:Connect(function(saved)
		if not touched then
			apply(saved)
		end
	end)
	Remotes.RequestKeybinds:FireServer()
end

function Keybinds.setCapturing(slot: number?)
	if Keybinds.capturing ~= slot then
		Keybinds.capturing = slot
		changed()
	end
end

return Keybinds
